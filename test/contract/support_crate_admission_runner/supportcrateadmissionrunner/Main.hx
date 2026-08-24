package supportcrateadmissionrunner;

#if macro
import haxe.io.Bytes;
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import eval.luv.File.FileMode;
import eval.luv.File.FileOpenFlag;
import eval.luv.File.FileSync;
import eval.luv.Result;
import reflaxe.rust.SupportCrateAdmissionRunner;
import reflaxe.rust.SupportCrateAdmissionRunner.SupportCrateAdmissionRunFailure;
import reflaxe.rust.SupportCrateAdmissionHelperLocator.SupportCrateAdmissionHelperLocation;
import sys.FileSystem;
#end

final class Main {
	#if macro
	public static macro function run():Expr {
		var expected = requiredDefine("support_crate_runner_expected");
		var executable = requiredDefine("support_crate_runner_executable");
		if (expected == "CleanupRejected") {
			var digest = requiredDefine("support_crate_runner_sha256");
			var location = new SupportCrateAdmissionHelperLocation("", executable, digest);
			var materializedPath:Null<String> = null;
			var blockerPath:Null<String> = null;
			var result = @:privateAccess SupportCrateAdmissionRunner.withValidatedExecutable(location, path -> {
				materializedPath = path;
				blockerPath = Path.directory(path) + "/cleanup-blocker";
				sys.io.File.saveContent(blockerPath, "block cleanup");
				return true;
			});
			if (result != null)
				Context.fatalError("cleanup failure retained a successful helper result", Context.currentPos());
			if (materializedPath == null || blockerPath == null || FileSystem.exists(materializedPath) || !FileSystem.exists(blockerPath))
				Context.fatalError("cleanup failure probe did not reach the expected private state", Context.currentPos());
			FileSystem.deleteFile(blockerPath);
			FileSystem.deleteDirectory(Path.directory(materializedPath));
			return macro null;
		}
		if (StringTools.startsWith(expected, "Replacement")) {
			var digest = requiredDefine("support_crate_runner_sha256");
			var marker = requiredDefine("support_crate_runner_marker");
			var deadline = requiredPositiveInt("support_crate_runner_deadline_ms");
			var location = new SupportCrateAdmissionHelperLocation("", executable, digest);
			var materializedPath:Null<String> = null;
			var execution = @:privateAccess SupportCrateAdmissionRunner.withValidatedExecutable(location, path -> {
				materializedPath = path;
				if (path == executable)
					Context.fatalError("validated helper was not privately materialized", Context.currentPos());
				var validatedOriginal = executable + ".validated";
				FileSystem.rename(executable, validatedOriginal);
				var replacement = switch FileSync.open(executable, [WRONLY, CREAT, EXCL, NOFOLLOW],
					[IRUSR, IWUSR, IXUSR, IRGRP, IXGRP, IROTH, IXOTH]) {
					case Ok(value): value;
					case Error(error): Context.fatalError('could not create replacement helper: ${error}', Context.currentPos());
				};
				var quotedMarker = StringTools.replace(marker, "'", "'\\''");
				var replacementBytes = Bytes.ofString("#!/bin/sh\nprintf sentinel\n: > '" + quotedMarker + "'\n");
				var replacementWritten = @:privateAccess SupportCrateAdmissionRunner.writeAll(replacement, replacementBytes);
				var replacementSynced = switch FileSync.fsync(replacement) {
					case Ok(_): true;
					case Error(_): false;
				};
				var replacementClosed = switch FileSync.close(replacement) {
					case Ok(_): true;
					case Error(_): false;
				};
				if (!replacementWritten || !replacementSynced || !replacementClosed)
					Context.fatalError("could not finish replacement helper", Context.currentPos());
				if (expected == "ReplacementStartFailed")
					FileSystem.deleteFile(path);
				return @:privateAccess SupportCrateAdmissionRunner.execute(path, Bytes.ofString("request"), deadline);
			});
			if (execution == null)
				Context.fatalError("validated helper was rejected", Context.currentPos());
			if (FileSystem.exists(marker))
				Context.fatalError("replacement helper executed", Context.currentPos());
			if (materializedPath == null || FileSystem.exists(materializedPath) || FileSystem.exists(Path.directory(materializedPath)))
				Context.fatalError("private helper materialization was not cleaned", Context.currentPos());
			var actual = switch execution.failure {
				case null: execution.stdout.toString() == "x" ? "ReplacementCompleted" : "Unexpected";
				case StartFailed: "ReplacementStartFailed";
				case TimedOut: "ReplacementTimedOut";
				case ExitFailed: "ReplacementExitFailed";
				case HelperInvalid | PipeFailed | StderrRejected | ProtocolRejected: "Unexpected";
			};
			if (actual != expected)
				Context.fatalError('expected `${expected}`, received `${actual}`', Context.currentPos());
			return macro null;
		}
		if (expected == "HelperValid" || expected == "HelperInvalid" || expected == "HelperMaterialized") {
			var digest = requiredDefine("support_crate_runner_sha256");
			var location = new SupportCrateAdmissionHelperLocation("", executable, digest);
			var valid = @:privateAccess SupportCrateAdmissionRunner.validHelper(location);
			var materialized = @:privateAccess SupportCrateAdmissionRunner.withValidatedExecutable(location, path -> path != executable);
			var actual = valid ? "HelperValid" : (materialized == true ? "HelperMaterialized" : "HelperInvalid");
			if (actual != expected)
				Context.fatalError('expected `${expected}`', Context.currentPos());
			return macro null;
		}
		var deadline = requiredPositiveInt("support_crate_runner_deadline_ms");
		var result = @:privateAccess SupportCrateAdmissionRunner.execute(executable, Bytes.ofString("request"), deadline);
		var actual = switch result.failure {
			case null: "Completed";
			case TimedOut: "TimedOut";
			case PipeFailed: "PipeFailed";
			case ExitFailed: "ExitFailed";
			case StderrRejected: "StderrRejected";
			case ProtocolRejected: "ProtocolRejected";
			case HelperInvalid | StartFailed: "Unexpected";
		};
		if (actual != expected)
			Context.fatalError('expected `${expected}`, received `${actual}`', Context.currentPos());
		if (actual == "Completed") {
			if (result.stdout.toString() != "x")
				Context.fatalError("completed probe did not retain exact stdout", Context.currentPos());
		} else if (result.stdout.length != 0) {
			Context.fatalError("failed execution retained stdout bytes", Context.currentPos());
		}
		return macro null;
	}

	static function requiredDefine(name:String):String {
		var value = Context.definedValue(name);
		if (value == null || value.length == 0)
			Context.fatalError('missing `${name}`', Context.currentPos());
		return value;
	}

	static function requiredPositiveInt(name:String):Int {
		var value = Std.parseInt(requiredDefine(name));
		if (value == null || value < 1)
			Context.fatalError('invalid `${name}`', Context.currentPos());
		return value;
	}
	#end
}
