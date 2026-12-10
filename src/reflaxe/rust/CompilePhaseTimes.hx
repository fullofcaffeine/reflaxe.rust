package reflaxe.rust;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;

/**
	Opt-in CPU-time report for one compilation, enabled with `-D reflaxe_rust_phase_times`.

	Why
	- Fast compilation is a top-priority goal. A whole-process timer says how long a compile took, not
	  where the time went, and wall-clock time on a loaded machine is noisy. CPU time per phase answers
	  both questions.

	What
	- `mark(label)` records the compiler's CPU time at a phase boundary (macro init, typing done, the
	  start of `onCompileStart`, the first class, `onCompileEnd`, output).
	- `start()` and `add(label, started)` accumulate the time of a repeated step, such as compiling each
	  class, under one label.
	- `report()` prints one table to stderr: each mark with the time since the previous mark, then the
	  accumulated steps, largest first. With a value, `-D reflaxe_rust_phase_times=<file>` writes the
	  table to that file instead (replacing it), because a compile-server request does not show the
	  server's stderr.

	How
	- `Sys.cpuTime()` in Haxe's eval interpreter is the compiler process's CPU time, so the first mark
	  also covers Haxe's startup and parsing, and the gap to the typing mark covers Haxe's typing. On a
	  compile server the process is the server, so the first row also counts every earlier request; the
	  rows after it are this request's.
	- State is reset at the start of every compilation, which also keeps compile-server requests apart.
	- When the define is absent, every call is one Bool check and nothing is recorded.
**/
class CompilePhaseTimes {
	static var enabled = false;
	static var marks:Array<{label:String, cpu:Float}> = [];
	static var totals:Map<String, Float> = [];
	static var counts:Map<String, Int> = [];

	/** Starts a new report for this compilation and records the first mark. **/
	public static function reset(firstLabel:String):Void {
		enabled = Context.defined("reflaxe_rust_phase_times");
		marks = [];
		totals = [];
		counts = [];
		mark(firstLabel);
	}

	/** Records the CPU time at a phase boundary. **/
	public static function mark(label:String):Void {
		if (enabled)
			marks.push({label: label, cpu: Sys.cpuTime()});
	}

	/** Records `label` only the first time it is reached in this compilation. **/
	public static function markOnce(label:String):Void {
		if (!enabled)
			return;
		for (existing in marks)
			if (existing.label == label)
				return;
		mark(label);
	}

	/** The CPU time to pass to `add` when a repeated step ends; 0 when the report is off. **/
	public static inline function start():Float {
		return enabled ? Sys.cpuTime() : 0.0;
	}

	/** Adds the CPU time since `started` to the accumulated step `label`. **/
	public static function add(label:String, started:Float):Void {
		if (!enabled)
			return;
		var spent = Sys.cpuTime() - started;
		totals.set(label, (totals.exists(label) ? totals.get(label) : 0.0) + spent);
		counts.set(label, (counts.exists(label) ? counts.get(label) : 0) + 1);
	}

	/** Prints the report once, with a final mark at `label`. **/
	public static function report(label:String):Void {
		if (!enabled)
			return;
		mark(label);
		var lines = [
			"[reflaxe.rust phase times] CPU seconds (cumulative, since previous mark)",
			"  garbage collector: " + CompilerGc.describe()
		];
		var previous = 0.0;
		for (entry in marks) {
			lines.push('  ${format(entry.cpu)}  +${format(entry.cpu - previous)}  ${entry.label}');
			previous = entry.cpu;
		}
		var labels = [for (key in totals.keys()) key];
		labels.sort((a, b) -> totals.get(b) > totals.get(a) ? 1 : (totals.get(b) < totals.get(a) ? -1 : 0));
		if (labels.length > 0)
			lines.push("  accumulated steps:");
		for (key in labels)
			lines.push('  ${format(totals.get(key))}  ${key} (${counts.get(key)} calls)');
		var file = Context.definedValue("reflaxe_rust_phase_times");
		if (file == null || file == "" || file == "1")
			Sys.stderr().writeString(lines.join("\n") + "\n");
		else
			sys.io.File.saveContent(file, lines.join("\n") + "\n");
		enabled = false;
	}

	static function format(seconds:Float):String {
		var hundredths = Math.round(seconds * 100);
		var whole = Std.int(hundredths / 100);
		var fraction = hundredths - whole * 100;
		return whole + "." + (fraction < 10 ? "0" : "") + fraction;
	}
}
#end
