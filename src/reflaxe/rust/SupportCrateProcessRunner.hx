package reflaxe.rust;

#if macro
import haxe.Exception;
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import eval.NativeString;
import eval.luv.Buffer;
import eval.luv.Handle;
import eval.luv.Loop;
import eval.luv.Pipe;
import eval.luv.Process;
import eval.luv.Result;
import eval.luv.Signal;
import eval.luv.Stream;
import eval.luv.Timer;
import eval.luv.UVError;

/** Closed outcomes for one bounded compiler-owned child process. */
enum SupportCrateProcessFailure {
	StartFailed;
	TimedOut;
	PipeFailed;
	ExitFailed;
	OutputLimitExceeded;
}

/** Complete bounded output from one successfully reaped child process. */
final class SupportCrateProcessOutput {
	public final stdout:Bytes;
	public final stderr:Bytes;

	public function new(stdout:Bytes, stderr:Bytes) {
		this.stdout = stdout;
		this.stderr = stderr;
	}
}

/** A child process either completes with bounded bytes or supplies no authority. */
enum SupportCrateProcessResult {
	Completed(output:SupportCrateProcessOutput);
	Failed(reason:SupportCrateProcessFailure);
}

/**
	Tracks one bounded child-process output pipe.

	Why / What / How
	- A child can write more data than the compiler may retain while its pipe still needs draining.
	- The state keeps accepted bytes, total count, limit status, read failure, and close status.
	- After a limit is crossed, reads continue but no more bytes enter the retained buffer.
**/
private final class SupportCrateProcessReadState {
	public final bytes = new BytesBuffer();
	public var total = 0;
	public var exceededLimit = false;
	public var failed = false;
	public var closed = false;

	public function new() {}

	public function append(buffer:Buffer, limit:Int):Void {
		var count = buffer.size();
		var retained = appendCount(count, limit);
		if (retained > 0)
			bytes.addBytes(buffer.toBytes(), 0, retained);
	}

	public function appendCount(count:Int, limit:Int):Int {
		if (count <= 0 || exceededLimit)
			return 0;
		if (limit < 0 || total < 0 || total > limit) {
			exceededLimit = true;
			total = limit < 0 ? 0 : limit;
			return 0;
		}
		var remaining = limit - total;
		if (remaining <= 0) {
			exceededLimit = true;
			total = limit;
			return 0;
		}
		var retained = count < remaining ? count : remaining;
		if (count > remaining) {
			total = limit;
			exceededLimit = true;
		} else {
			total += count;
		}
		return retained;
	}
}

/**
	Runs one compiler-owned child process with bounded, concurrent I/O.

	Why
	- Haxe 4.3 macros cannot create threads, and sequential pipe reads can deadlock when either child
	  output fills its operating-system buffer.
	- Source admission and private Cargo validation must share the same timeout, reaping, and output
	  failure semantics.

	What
	- Runs an exact executable path with explicit arguments, working directory, and environment.
	- Writes one bounded stdin value while stdout, stderr, process exit, and a deadline stay active.

	How
	- The eval/libuv loop owns all pipes and the process watcher until exit.
	- Any start, pipe, timeout, exit, or output-limit uncertainty returns a closed failure and no bytes.
	- Callers interpret successful bytes through their own typed protocol boundary.
**/
final class SupportCrateProcessRunner {
	public static function run(executablePath:String, arguments:Array<String>, input:Bytes, workingDirectory:Null<String>,
		environment:Null<Map<String, String>>, wallMilliseconds:Int, stdoutLimit:Int, stderrLimit:Int):SupportCrateProcessResult {
		var loop = switch Loop.init() {
			case Ok(value): value;
			case Error(_): return Failed(StartFailed);
		};
		var stdinPipe = switch Pipe.init(loop) {
			case Ok(value): value;
			case Error(_):
				loop.close();
				return Failed(StartFailed);
		};
		var stdoutPipe = switch Pipe.init(loop) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				loop.run(DEFAULT);
				loop.close();
				return Failed(StartFailed);
		};
		var stderrPipe = switch Pipe.init(loop) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				closeHandle(stdoutPipe);
				loop.run(DEFAULT);
				loop.close();
				return Failed(StartFailed);
		};
		var timer = switch Timer.init(loop) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				closeHandle(stdoutPipe);
				closeHandle(stderrPipe);
				loop.run(DEFAULT);
				loop.close();
				return Failed(StartFailed);
		};

		var stdout = new SupportCrateProcessReadState();
		var stderr = new SupportCrateProcessReadState();
		var pipeFailed = false;
		var timedOut = false;
		var exitCode:Null<Int> = null;
		var terminationSignal:Null<Int> = null;
		var process:Null<Process> = null;
		var finishIfComplete:Void->Void = () -> {
			if (exitCode != null && stdout.closed && stderr.closed)
				stopAndCloseTimer(timer);
		};
		var options:eval.luv.Process.ProcessOptions = {
			redirect: [
				Process.toParentPipe(Process.stdin, stdinPipe, true, false, false),
				Process.toParentPipe(Process.stdout, stdoutPipe, false, true, false),
				Process.toParentPipe(Process.stderr, stderrPipe, false, true, false)
			],
			onExit: (_, status, signal) -> {
				exitCode = status.toInt();
				terminationSignal = signal;
				if (process != null)
					closeHandle(process);
				finishIfComplete();
			}
		};
		if (workingDirectory != null)
			options.workingDirectory = workingDirectory;
		if (environment != null) {
			var childEnvironment:Map<String, NativeString> = [];
			for (name => value in environment)
				childEnvironment.set(name, NativeString.fromString(value));
			options.environment = childEnvironment;
		}
		// libuv requires argv[0] explicitly. Keep it separate from caller arguments so the child sees
		// exactly the requested user-argument count.
		var childArguments:Array<NativeString> = [NativeString.fromString(executablePath)];
		for (argument in arguments)
			childArguments.push(NativeString.fromString(argument));
		process = switch Process.spawn(loop, executablePath, childArguments, options) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				closeHandle(stdoutPipe);
				closeHandle(stderrPipe);
				closeHandle(timer);
				loop.run(DEFAULT);
				loop.close();
				return Failed(StartFailed);
		};

		try {
			#if support_crate_admission_test_throw_after_spawn
			throw new Exception("injected post-spawn failure");
			#end
			startRead(stdoutPipe, stdout, stdoutLimit, finishIfComplete);
			startRead(stderrPipe, stderr, stderrLimit, finishIfComplete);
			var requestBuffer = Buffer.fromBytes(input);
			Stream.write(stdinPipe, [requestBuffer], (result, _) -> {
				switch result {
					case Error(_): pipeFailed = true;
					case Ok(_):
				}
				Stream.shutdown(stdinPipe, shutdownResult -> {
					switch shutdownResult {
						case Error(_): pipeFailed = true;
						case Ok(_):
					}
					closeHandle(stdinPipe);
					finishIfComplete();
				});
			});
			switch timer.start(() -> {
				timedOut = true;
				if (process != null && exitCode == null && !killProcess(process))
					pipeFailed = true;
				closeHandle(stdinPipe);
				closeHandle(stdoutPipe);
				closeHandle(stderrPipe);
				stopAndCloseTimer(timer);
			}, wallMilliseconds) {
				case Error(_):
					pipeFailed = true;
					if (exitCode == null)
						killProcess(process);
					closeHandle(stdinPipe);
					closeHandle(stdoutPipe);
					closeHandle(stderrPipe);
					stopAndCloseTimer(timer);
				case Ok(_):
			}

			loop.run(DEFAULT);
		} catch (_:Exception) {
			if (process != null && exitCode == null)
				killProcess(process);
			closeHandle(stdinPipe);
			closeHandle(stdoutPipe);
			closeHandle(stderrPipe);
			stopAndCloseTimer(timer);
			try {
				loop.run(DEFAULT);
			} catch (_:Exception) {}
			try {
				loop.close();
			} catch (_:Exception) {}
			return Failed(PipeFailed);
		}
		loop.close();
		if (timedOut)
			return Failed(TimedOut);
		if (pipeFailed || stdout.failed || stderr.failed || !stdout.closed || !stderr.closed)
			return Failed(PipeFailed);
		if (exitCode == null || exitCode != 0 || terminationSignal == null || terminationSignal != 0)
			return Failed(ExitFailed);
		if (stdout.exceededLimit || stderr.exceededLimit)
			return Failed(OutputLimitExceeded);
		return Completed(new SupportCrateProcessOutput(stdout.bytes.getBytes(), stderr.bytes.getBytes()));
	}

	static function startRead(pipe:Pipe, state:SupportCrateProcessReadState, limit:Int, onClosed:Void->Void):Void {
		Stream.readStart(pipe, result -> switch result {
			case Ok(buffer):
				if (buffer.size() > 0)
					state.append(buffer, limit);
			case Error(UV_EOF):
				state.closed = true;
				Stream.readStop(pipe);
				closeHandle(pipe);
				onClosed();
			case Error(_):
				state.failed = true;
				state.closed = true;
				Stream.readStop(pipe);
				closeHandle(pipe);
				onClosed();
		});
	}

	static function stopAndCloseTimer(timer:Timer):Void {
		if (!Handle.isClosing(timer)) {
			timer.stop();
			closeHandle(timer);
		}
	}

	static function killProcess(process:Process):Bool {
		// Haxe 4.3.7 declares Process.kill(), but evalLuv.ml does not bind that instance method.
		return switch Process.killPid(process.pid(), SIGKILL) {
			case Ok(_): true;
			case Error(_): false;
		};
	}

	static function closeHandle(handle:Handle):Void {
		if (!Handle.isClosing(handle))
			Handle.close(handle, () -> {});
	}
}
#end
