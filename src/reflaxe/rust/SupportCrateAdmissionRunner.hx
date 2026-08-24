package reflaxe.rust;

#if macro
import haxe.Exception;
import haxe.crypto.Sha256;
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import sys.FileSystem;
import eval.luv.Buffer;
import eval.luv.File as LuvFile;
import eval.luv.File.FileMode;
import eval.luv.File.FileOpenFlag;
import eval.luv.File.FileSync;
import eval.luv.Handle;
import eval.luv.Loop;
import eval.luv.Pipe;
import eval.luv.Path as LuvPath;
import eval.luv.Process;
import eval.luv.Result;
import eval.luv.Signal;
import eval.luv.Stream;
import eval.luv.Timer;
import eval.luv.UVError;
import eval.integers.Int64;
import eval.integers.UInt64;
import reflaxe.rust.SupportCrateAdmissionHelperLocator.SupportCrateAdmissionHelperLocation;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionClasspathBinding;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionDeclaration;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionProtocolError;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionRequest;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionResponse;
import reflaxe.rust.SupportCrateRequestPlan.SupportCrateRequestPlan;

/** Closed local reasons why the package-owned admission helper did not produce authority. */
enum SupportCrateAdmissionRunFailure {
	HelperInvalid;
	StartFailed;
	TimedOut;
	PipeFailed;
	ExitFailed;
	StderrRejected;
	ProtocolRejected;
}

/** The helper either returns one fully decoded response or no source authority. */
enum SupportCrateAdmissionRunResult {
	Completed(response:SupportCrateAdmissionResponse);
	Failed(reason:SupportCrateAdmissionRunFailure);
}

private final class SupportCrateAdmissionReadState {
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
	Runs the exact package-owned source-admission helper once per compiler request.

	Haxe 4.3 does not permit creating threads inside a macro. The runner therefore
	uses the compiler's eval/libuv event loop. stdin, stdout, stderr, process exit,
	and the deadline remain active together, so a full pipe cannot deadlock Haxe.
	Every buffer is bounded. Any process or protocol uncertainty discards all bytes.
**/
final class SupportCrateAdmissionRunner {
	static inline final MAX_HELPER_BYTES = 4 * 1024 * 1024;
	static inline final MAX_STDERR_BYTES = 64 * 1024;
	static inline final WALL_MILLISECONDS = 15 * 1000;

	public static function run(location:SupportCrateAdmissionHelperLocation, plan:SupportCrateRequestPlan,
		activeClasspaths:Array<String>):SupportCrateAdmissionRunResult {
		var request = requestFor(plan, activeClasspaths);
		var requestBytes:Bytes;
		try {
			requestBytes = SupportCrateAdmissionProtocol.encodeRequest(request);
		} catch (_:SupportCrateAdmissionProtocolError) {
			return Failed(ProtocolRejected);
		}
		var execution = withValidatedExecutable(location, executablePath -> execute(executablePath, requestBytes, WALL_MILLISECONDS));
		if (execution == null)
			return Failed(HelperInvalid);
		if (execution.failure != null)
			return Failed(execution.failure);
		try {
			return Completed(SupportCrateAdmissionProtocol.decodeResponse(execution.stdout, request.classpaths().length,
				request.declarations().length));
		} catch (_:SupportCrateAdmissionProtocolError) {
			return Failed(ProtocolRejected);
		}
	}

	static function execute(executablePath:String, requestBytes:Bytes, wallMilliseconds:Int):{
		stdout:Bytes,
		failure:Null<SupportCrateAdmissionRunFailure>
	} {
		var loop = switch Loop.init() {
			case Ok(value): value;
			case Error(_): return failedExecution(StartFailed);
		};
		var stdinPipe = switch Pipe.init(loop) {
			case Ok(value): value;
			case Error(_):
				loop.close();
				return failedExecution(StartFailed);
		};
		var stdoutPipe = switch Pipe.init(loop) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				loop.run(DEFAULT);
				loop.close();
				return failedExecution(StartFailed);
		};
		var stderrPipe = switch Pipe.init(loop) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				closeHandle(stdoutPipe);
				loop.run(DEFAULT);
				loop.close();
				return failedExecution(StartFailed);
		};
		var timer = switch Timer.init(loop) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				closeHandle(stdoutPipe);
				closeHandle(stderrPipe);
				loop.run(DEFAULT);
				loop.close();
				return failedExecution(StartFailed);
		};

		var stdout = new SupportCrateAdmissionReadState();
		var stderr = new SupportCrateAdmissionReadState();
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
		process = switch Process.spawn(loop, executablePath, [], options) {
			case Ok(value): value;
			case Error(_):
				closeHandle(stdinPipe);
				closeHandle(stdoutPipe);
				closeHandle(stderrPipe);
				closeHandle(timer);
				loop.run(DEFAULT);
				loop.close();
				return failedExecution(StartFailed);
		};

		try {
			#if support_crate_admission_test_throw_after_spawn
			throw new Exception("injected post-spawn failure");
			#end
			startRead(stdoutPipe, stdout, SupportCrateAdmissionProtocol.MAX_RESPONSE_BYTES, finishIfComplete);
			startRead(stderrPipe, stderr, MAX_STDERR_BYTES, finishIfComplete);
			var requestBuffer = Buffer.fromBytes(requestBytes);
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
			return failedExecution(PipeFailed);
		}
		loop.close();
		if (timedOut)
			return failedExecution(TimedOut);
		if (pipeFailed || stdout.failed || stderr.failed || !stdout.closed || !stderr.closed)
			return failedExecution(PipeFailed);
		if (exitCode == null || exitCode != 0 || terminationSignal == null || terminationSignal != 0)
			return failedExecution(ExitFailed);
		if (stderr.exceededLimit || stderr.total != 0)
			return failedExecution(StderrRejected);
		if (stdout.exceededLimit)
			return failedExecution(ProtocolRejected);
		return {stdout: stdout.bytes.getBytes(), failure: null};
	}

	static function startRead(pipe:Pipe, state:SupportCrateAdmissionReadState, limit:Int, onClosed:Void->Void):Void {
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
		// Haxe 4.3.7 declares Process.kill(), but evalLuv.ml does not bind that
		// instance method. Derive the PID only from this still-open owned watcher,
		// then retain the watcher until onExit closes it after child reaping.
		return switch Process.killPid(process.pid(), SIGKILL) {
			case Ok(_): true;
			case Error(_): false;
		};
	}

	static function closeHandle(handle:Handle):Void {
		if (!Handle.isClosing(handle))
			Handle.close(handle, () -> {});
	}

	static function failedExecution(reason:SupportCrateAdmissionRunFailure):{
		stdout:Bytes,
		failure:Null<SupportCrateAdmissionRunFailure>
	} {
		return {stdout: Bytes.alloc(0), failure: reason};
	}

	static function requestFor(plan:SupportCrateRequestPlan, activeClasspaths:Array<String>):SupportCrateAdmissionRequest {
		var classpathValues = activeClasspaths.copy();
		if (classpathValues.length == 0)
			classpathValues.push("");
		var classpaths = [for (index in 0...classpathValues.length)
			new SupportCrateAdmissionClasspathBinding(index, classpathValues[index])];
		var requests = plan.requests();
		var declarations = [for (index in 0...requests.length)
			new SupportCrateAdmissionDeclaration(index, requests[index].sourceRootSegments())];
		return new SupportCrateAdmissionRequest(classpaths, declarations);
	}

	/**
		Runs one callback with an exact validated helper that has executable mode.

		Why / What / How
		- Haxelib 4.1 installs regular ZIP entries as mode `0644`, even when the archive records `0755`.
		- Accept only the exact package digest in either a safe executable mode or the exact installed
		  `0644` mode. Always copy the descriptor-read bytes into a private `mkdtemp` directory.
		- Create the temporary file exclusively with owner-only access, write through its open descriptor,
		  sync and revalidate it, run only that private path, then remove it on every return.
	**/
	static function withValidatedExecutable<T>(location:SupportCrateAdmissionHelperLocation, callback:String->T):Null<T> {
		var inspected = inspectHelper(location);
		if (inspected == null)
			return null;

		var tempRoot = switch LuvPath.tmpdir() {
			case Ok(value): value.toString();
			case Error(_): return null;
		};
		var tempDirectory = switch FileSync.mkdtemp(tempRoot + "/hxrs-support-crate-admission-XXXXXX") {
			case Ok(value): value.toString();
			case Error(_): return null;
		};
		var executablePath = tempDirectory + "/helper";
		var output = switch FileSync.open(executablePath, [WRONLY, CREAT, EXCL, NOFOLLOW], [IRUSR, IWUSR, IXUSR]) {
			case Ok(value): value;
			case Error(_):
				FileSync.rmdir(tempDirectory);
				return null;
		};
		var wroteAll = writeAll(output, inspected.bytes);
		var synced = switch FileSync.fsync(output) {
			case Ok(_): true;
			case Error(_): false;
		};
		var closed = switch FileSync.close(output) {
			case Ok(_): true;
			case Error(_): false;
		};
		if (!wroteAll || !synced || !closed) {
			removeMaterializedHelper(executablePath, tempDirectory);
			return null;
		}

		var materialized = inspectHelper(new SupportCrateAdmissionHelperLocation(location.packageRoot, executablePath,
			location.expectedSha256));
		if (materialized == null || !materialized.executable) {
			removeMaterializedHelper(executablePath, tempDirectory);
			return null;
		}
		try {
			var result = callback(executablePath);
			return removeMaterializedHelper(executablePath, tempDirectory) ? result : null;
		} catch (error:Exception) {
			removeMaterializedHelper(executablePath, tempDirectory);
			throw error;
		}
	}

	static function validHelper(location:SupportCrateAdmissionHelperLocation):Bool {
		var inspected = inspectHelper(location);
		return inspected != null && inspected.executable;
	}

	static function inspectHelper(location:SupportCrateAdmissionHelperLocation):Null<{
		bytes:Bytes,
		executable:Bool,
		installedMode:Bool
	}> {
		try {
			if (!FileSystem.exists(location.executablePath) || FileSystem.isDirectory(location.executablePath))
				return null;
			var opened = switch FileSync.open(location.executablePath, [RDONLY, NOFOLLOW]) {
				case Ok(value): value;
				case Error(_): return null;
			};
			var stat = switch FileSync.fstat(opened) {
				case Ok(value): value;
				case Error(_):
					FileSync.close(opened);
					return null;
			};
			if (!LuvFile.testMode([IFREG], stat.mode) || stat.nlink != UInt64.ONE || stat.size == UInt64.ZERO
				|| stat.size > UInt64.ofInt(MAX_HELPER_BYTES)) {
				FileSync.close(opened);
				return null;
			}
			var bytes = readAll(opened, stat.size.toInt());
			var closed = switch FileSync.close(opened) {
				case Ok(_): true;
				case Error(_): false;
			};
			if (!closed || bytes == null || Sha256.make(bytes).toHex() != location.expectedSha256)
				return null;

			var special = LuvFile.testMode([ISUID], stat.mode) || LuvFile.testMode([ISGID], stat.mode)
				|| LuvFile.testMode([ISVTX], stat.mode);
			var externallyWritable = LuvFile.testMode([IWGRP], stat.mode) || LuvFile.testMode([IWOTH], stat.mode);
			var executable = LuvFile.testMode([IRUSR, IXUSR], stat.mode) && !special && !externallyWritable;
			var installedMode = LuvFile.testMode([IRUSR, IWUSR, IRGRP, IROTH], stat.mode)
				&& !LuvFile.testMode([IXUSR], stat.mode) && !LuvFile.testMode([IXGRP], stat.mode)
				&& !LuvFile.testMode([IXOTH], stat.mode) && !special && !externallyWritable;
			return executable || installedMode ? {bytes: bytes, executable: executable, installedMode: installedMode} : null;
		} catch (_:Exception) {
			return null;
		}
	}

	static function readAll(file:LuvFile, size:Int):Null<Bytes> {
		var buffer = Buffer.create(size);
		var offset = 0;
		while (offset < size) {
			var count = switch FileSync.read(file, Int64.ofInt(offset), [buffer.sub(offset, size - offset)]) {
				case Ok(value): value.toInt();
				case Error(_): return null;
			};
			if (count <= 0)
				return null;
			offset += count;
		}
		return buffer.toBytes();
	}

	static function writeAll(file:LuvFile, bytes:Bytes):Bool {
		var buffer = Buffer.fromBytes(bytes);
		var offset = 0;
		while (offset < bytes.length) {
			var count = switch FileSync.write(file, Int64.ofInt(offset), [buffer.sub(offset, bytes.length - offset)]) {
				case Ok(value): value.toInt();
				case Error(_): return false;
			};
			if (count <= 0)
				return false;
			offset += count;
		}
		return true;
	}

	/**
		Removes one private helper materialization and reports its final directory state.

		Why / What / How
		- A callback can remove the helper before this function runs, so `unlink` can report a safe missing-file error.
		- The private directory is empty only when the helper and every unexpected child are absent.
		- `rmdir` is the final authority. A failed directory removal invalidates a successful callback result.
	**/
	static function removeMaterializedHelper(executablePath:String, tempDirectory:String):Bool {
		FileSync.unlink(executablePath);
		return switch FileSync.rmdir(tempDirectory) {
			case Ok(_): true;
			case Error(_): false;
		};
	}
}
#end
