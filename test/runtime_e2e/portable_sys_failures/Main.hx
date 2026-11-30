import haxe.io.Eof;
import haxe.io.Error;
import haxe.io.Bytes;

class Main {
	static function closedPipePayload():String {
		return StringTools.rpad("", "x", 2048);
	}

	static function classifyIo(error:Error):String {
		return switch (error) {
			case Custom(_): "io_custom";
			case _: "wrong_io_error";
		}
	}

	static function catchIo(operation:Void->Void):String {
		try {
			operation();
			return "not_caught";
		} catch (error:Error) {
			return classifyIo(error);
		} catch (_:Dynamic) {
			return "wrong_error";
		}
	}

	/**
	 * Why: Source-shape checks alone cannot observe an unexpected compile-time rewrite.
	 * What: Exercises every Error classifier branch and each catchIo outcome directly.
	 * How: Prints exact markers that the isolated Rust subprocess checker validates.
	 */
	static function observerControls():Void {
		var stdout = Sys.stdout();
		printOutcome(stdout, "classifier_custom", classifyIo(Error.Custom("control")));
		printOutcome(stdout, "classifier_blocked", classifyIo(Error.Blocked));
		printOutcome(stdout, "classifier_overflow", classifyIo(Error.Overflow));
		printOutcome(stdout, "classifier_outside_bounds", classifyIo(Error.OutsideBounds));
		printOutcome(stdout, "catch_no_throw", catchIo(() -> {}));
		printOutcome(stdout, "catch_custom", catchIo(() -> {
			throw Error.Custom("control");
		}));
		printOutcome(stdout, "catch_outside_bounds", catchIo(() -> {
			throw Error.OutsideBounds;
		}));
		printOutcome(stdout, "catch_dynamic", catchIo(() -> {
			throw "control";
		}));
	}

	static function printOutcome(out:haxe.io.Output, label:String, outcome:String):Void {
		out.writeString(label + "=" + outcome + "\n");
		out.writeString(label + "_continued=true\n");
		out.flush();
	}

	static function brokenStdoutWriteBytes():Void {
		var bytes = Bytes.ofString(closedPipePayload());
		var stdout = Sys.stdout();
		var length = bytes.length;
		var outcome = catchIo(() -> {
			stdout.writeBytes(bytes, 0, length);
		});
		printOutcome(Sys.stderr(), "broken_stdout_write_bytes", outcome);
	}

	static function brokenSysPrint():Void {
		var payload = closedPipePayload();
		var outcome = catchIo(() -> {
			Sys.print(payload);
		});
		printOutcome(Sys.stderr(), "broken_sys_print", outcome);
	}

	static function brokenStderrWriteBytes():Void {
		var bytes = Bytes.ofString(closedPipePayload());
		var stderr = Sys.stderr();
		var length = bytes.length;
		var outcome = catchIo(() -> {
			stderr.writeBytes(bytes, 0, length);
		});
		printOutcome(Sys.stdout(), "broken_stderr_write_bytes", outcome);
	}

	static function invalidSetCwd(path:String):Void {
		var before = Sys.getCwd();
		var outcome = "not_caught";
		try {
			Sys.setCwd(path);
		} catch (_:String) {
			outcome = "caught";
		}
		Sys.println("set_cwd=" + outcome);
		Sys.println("set_cwd_unchanged=" + (Sys.getCwd() == before));
		Sys.println("set_cwd_continued=true");
	}

	static function stdinRead(label:String):Void {
		var stdin = Sys.stdin();
		var outcome = "byte";
		try {
			stdin.readByte();
		} catch (_:Eof) {
			outcome = "eof";
		} catch (error:Error) {
			outcome = classifyIo(error);
		} catch (_:Dynamic) {
			outcome = "wrong_error";
		}
		printOutcome(Sys.stdout(), label, outcome);
	}

	static function cpuTimeDisposition():Void {
		var outcome = "stable_value";
		try {
			Sys.cpuTime();
		} catch (_:Dynamic) {
			outcome = "experimental";
		}
		printOutcome(Sys.stdout(), "cpu_time", outcome);
	}

	static function missingDirectCommand(path:String):Void {
		var outcome = "not_caught";
		try {
			Sys.command(path, []);
		} catch (_:String) {
			outcome = "caught";
		} catch (_:Dynamic) {
			outcome = "wrong_error";
		}
		printOutcome(Sys.stdout(), "missing_direct_command", outcome);
	}

	static function invalidEnvironmentName():Void {
		var invalidName = "REFLAXE" + String.fromCharCode(0) + "RUST";
		var getOutcome = "not_caught";
		try {
			Sys.getEnv(invalidName);
		} catch (_:String) {
			getOutcome = "caught";
		} catch (_:Dynamic) {
			getOutcome = "wrong_error";
		}
		printOutcome(Sys.stdout(), "invalid_get_env", getOutcome);

		var putOutcome = "not_caught";
		try {
			Sys.putEnv(invalidName, "value");
		} catch (_:String) {
			putOutcome = "caught";
		} catch (_:Dynamic) {
			putOutcome = "wrong_error";
		}
		printOutcome(Sys.stdout(), "invalid_put_env", putOutcome);

		var valueOutcome = "not_caught";
		try {
			Sys.putEnv("REFLAXE_RUST_INVALID_ENV_VALUE", "value" + String.fromCharCode(0));
		} catch (_:String) {
			valueOutcome = "caught";
		} catch (_:Dynamic) {
			valueOutcome = "wrong_error";
		}
		printOutcome(Sys.stdout(), "invalid_put_env_value", valueOutcome);
	}

	static function main():Void {
		var mode = Sys.args()[0];
		switch (mode) {
			case "observer-controls": observerControls();
			case "broken-stdout-write-bytes": brokenStdoutWriteBytes();
			case "broken-sys-print": brokenSysPrint();
			case "broken-stderr-write-bytes": brokenStderrWriteBytes();
			case "stdin-error": stdinRead("stdin_error");
			case "stdin-eof": stdinRead("stdin_eof");
			case "cpu-time": cpuTimeDisposition();
			case "missing-command": missingDirectCommand(Sys.args()[1]);
			case "invalid-env": invalidEnvironmentName();
			case "invalid-set-cwd": invalidSetCwd(Sys.args()[1]);
			case _: throw "unknown portable Sys failure-contract mode: " + mode;
		}
	}
}
