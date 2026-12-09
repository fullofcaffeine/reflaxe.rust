package reflaxe.rust.facts;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;

/**
	Records, for each generated class or enum, the whole-program questions its lowering asked and the
	answers it got.

	Why
	- A class's Rust depends on its own typed code, on the declarations it uses (Haxe re-types the class
	  when one changes), on build settings, and on answers about the rest of the program
	  (`FactQuery`). Reusing saved Rust is only safe when those answers are still the same, so they
	  must be written down per class (haxe_rust-qpam step 8).
	- An answer that changes while classes are being lowered means one class saw a half-built index;
	  this check catches that bug class directly.

	What
	- `-D reflaxe_rust_facts_log` turns recording on; `RustCompiler` then writes `facts_read_log.txt`
	  with one sorted line per unit, question and key: `unit<TAB>query<TAB>key<TAB>answer`.
	- A unit is one lowered class or enum (`class:pack.Name`, `enum:pack.Name`). Questions asked
	  outside a unit (start-of-compile analyses, end-of-compile output) are not recorded; later steps
	  give them their own units.
	- If a question gets a different answer later in the same compilation, in another unit or the same
	  one, compilation stops with an internal compiler error.

	How
	- Passive: recording never returns a value to lowering, so it cannot change the generated Rust.
	- Static, because some questions are asked from code without a compiler instance. Haxe's macro
	  interpreter re-runs static initializers on each compile-server request, and `reset` runs in
	  `RustCompiler.new`, so nothing outlives one compilation.
	- When recording is off, `record` is one Bool test.
	- Recording happens at the outermost question, after any index or cache, so a second class asking
	  the same question gets its own entry. Answers hidden inside shared caches (for example the Rust
	  type cache) are not seen yet; that is step 8b.
**/
class FactReadLog {
	public static var enabled(default, null):Bool = false;

	static var currentUnit:Null<String> = null;
	static var unitEntries:Map<String, Map<String, String>> = [];
	static var answerByQuestion:Map<String, String> = [];

	/** Starts a new compilation's log; `enabled` comes from `-D reflaxe_rust_facts_log`. **/
	public static function reset(enable:Bool):Void {
		enabled = enable;
		currentUnit = null;
		unitEntries = [];
		answerByQuestion = [];
	}

	/** Starts recording for one lowered declaration, for example `beginUnit("class", "pack.Name")`. **/
	public static inline function beginUnit(kind:String, key:String):Void {
		if (enabled)
			currentUnit = kind + ":" + key;
	}

	public static inline function endUnit():Void {
		currentUnit = null;
	}

	/** Records the answer lowering acted on. Call it after any index or cache lookup. **/
	public static inline function record(query:FactQuery, key:String, answer:String):Void {
		if (enabled)
			recordEnabled(query, key, answer);
	}

	static function recordEnabled(query:FactQuery, key:String, answer:String):Void {
		if (currentUnit == null)
			return;
		var question = (query : String) + "\t" + key;
		var earlier = answerByQuestion.get(question);
		if (earlier == null) {
			answerByQuestion.set(question, answer);
		} else if (earlier != answer) {
			Context.error("internal compiler error: whole-program question `" + (query : String) + "` for `" + key
				+ "` was answered `" + earlier + "` and later `" + answer + "` (in " + currentUnit
				+ ") during one compilation; please report this", Context.currentPos());
		}
		var entries = unitEntries.get(currentUnit);
		if (entries == null) {
			entries = [];
			unitEntries.set(currentUnit, entries);
		}
		entries.set(question, answer);
	}

	/** Every recorded entry, one sorted `unit<TAB>query<TAB>key<TAB>answer` line each. **/
	public static function dump():String {
		var lines:Array<String> = [];
		for (unit => entries in unitEntries) {
			for (question => answer in entries)
				lines.push(unit + "\t" + question + "\t" + answer);
		}
		lines.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return lines.length == 0 ? "" : lines.join("\n") + "\n";
	}
}
#end
