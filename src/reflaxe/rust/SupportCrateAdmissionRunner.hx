package reflaxe.rust;

#if macro
import haxe.Exception;
import haxe.crypto.Sha256;
import haxe.io.Bytes;
import sys.FileSystem;
import eval.luv.Buffer;
import eval.luv.File as LuvFile;
import eval.luv.File.FileMode;
import eval.luv.File.FileOpenFlag;
import eval.luv.File.FileSync;
import eval.luv.Path as LuvPath;
import eval.luv.Result;
import eval.integers.Int64;
import eval.integers.UInt64;
import reflaxe.rust.SupportCrateAdmissionHelperLocator.SupportCrateAdmissionHelperLocation;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionClasspathBinding;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionDeclaration;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionProtocolError;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionRequest;
import reflaxe.rust.SupportCrateAdmissionProtocol.SupportCrateAdmissionResponse;
import reflaxe.rust.SupportCrateProcessRunner.SupportCrateProcessFailure;
import reflaxe.rust.SupportCrateProcessRunner.SupportCrateProcessResult;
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
		return switch SupportCrateProcessRunner.run(executablePath, [], requestBytes, null, null,
			wallMilliseconds, SupportCrateAdmissionProtocol.MAX_RESPONSE_BYTES, MAX_STDERR_BYTES) {
			case Failed(reason):
				failedExecution(switch reason {
					case StartFailed: StartFailed;
					case TimedOut: TimedOut;
					case PipeFailed: PipeFailed;
					case ExitFailed: ExitFailed;
					case OutputLimitExceeded: ProtocolRejected;
				});
			case Completed(output):
				output.stderr.length == 0 ? {stdout: output.stdout, failure: null} : failedExecution(StderrRejected);
		};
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
