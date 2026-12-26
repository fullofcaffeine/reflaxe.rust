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
	  the same question gets its own entry.
	- A cache shared by all classes would hide reads from every class after the first that computes a
	  value. Such a cache opens a frame around the computation (`openFrame`/`closeFrame`); the frame
	  collects every read made inside it, the reads are saved with the cached value, and a cache hit
	  replays them into the asking class (`useSaved`). Frames nest, and they collect reads even
	  outside a unit, so a value computed before lowering still reports its reads to the classes that
	  use it.
**/
class FactReadLog {
	public static var enabled(default, null):Bool = false;

	static var currentUnit:Null<String> = null;
	static var unitEntries:Map<String, Map<String, String>> = [];
	static var answerByQuestion:Map<String, String> = [];
	static var frames:Array<Array<FactRead>> = [];
	static var savedReads:Map<String, Array<FactRead>> = [];
	static var recomputeAll:Bool = false;
	static var muted:Int = 0;
	static var paused:Bool = false;
	static var unitBeforePause:Null<String> = null;

	/** How many of the innermost-last open frames saw an effect (`noteEffect`); frames below this index did. **/
	static var framesWithEffect:Int = 0;

	/**
		Starts a new compilation's log. `enabled` comes from `-D reflaxe_rust_facts_log`; `recompute` from
		`-D reflaxe_rust_facts_no_memo`, under which framed caches never answer from a stored value.
	**/
	public static function reset(enable:Bool, recompute:Bool):Void {
		enabled = enable;
		recomputeAll = recompute;
		currentUnit = null;
		unitEntries = [];
		answerByQuestion = [];
		frames = [];
		savedReads = [];
		muted = 0;
		framesWithEffect = 0;
		paused = false;
		unitBeforePause = null;
	}

	/**
		Detaches the current unit until `resume`, so the compiler can ask questions again (the
		end-of-compile self-check, and step 10 before it reuses a unit) without adding reads to any unit.
		Cache frames still collect reads, so a value a cache stores meanwhile saves the reads that made it
		and replays them on a later hit. A unit must not start while paused. Does not nest.
	**/
	public static function pause():Void {
		if (paused)
			Context.error("internal compiler error: whole-program read log paused twice", Context.currentPos());
		// Paused inside a cache computation, the questions asked next would be saved with that value.
		if (frames.length > 0)
			Context.error('internal compiler error: whole-program read log paused with ${frames.length} cache frame(s) open',
				Context.currentPos());
		paused = true;
		unitBeforePause = currentUnit;
		currentUnit = null;
	}

	/** Whether reads belong to no unit now, so a nested question needs no `pause` of its own. **/
	public static inline function isPaused():Bool
		return paused;

	public static function resume():Void {
		currentUnit = unitBeforePause;
		unitBeforePause = null;
		paused = false;
	}

	/**
		Installs a reused unit's saved entries in the current unit (`UnitCache`), so the log and the next
		cache entry equal what lowering would have recorded. The saved answers still hold: the plan asked
		each again.
	**/
	public static function adopt(reads:Map<String, String>):Void {
		if (!enabled)
			return;
		for (question => answer in reads) {
			var tab = question.indexOf("\t");
			var query:FactQuery = cast question.substr(0, tab);
			if (query == OutputFile)
				recordOutputFile(answer);
			else
				recordEnabled(query, question.substr(tab + 1), answer);
		}
	}

	/**
		Forgets every unit whose name starts with `prefix`, and their answers in the changed-answer check.
		Representation analysis records units `analysis:...` before lowering; after a late struct rejection
		it runs again with a changed `struct-kind` answer, and the earlier pass's rows must not count.
	**/
	public static function dropUnits(prefix:String):Void {
		if (!enabled)
			return;
		for (unit in [for (unit in unitEntries.keys()) unit])
			if (StringTools.startsWith(unit, prefix))
				unitEntries.remove(unit);
		answerByQuestion = [];
		var outputFile = (FactQuery.OutputFile : String) + "\t";
		for (entries in unitEntries)
			for (question => answer in entries)
				if (!StringTools.startsWith(question, outputFile))
					answerByQuestion.set(question, answer);
	}

	/** A copy of one unit's entries (`query<TAB>key` to answer, output file included), for `UnitCache`. **/
	public static function unitReadsCopy(unit:String):Map<String, String> {
		var entries = unitEntries.get(unit);
		return entries == null ? [] : entries.copy();
	}

	/** Every recorded read except output files, as sorted `{unit, query, key, answer}` rows. **/
	public static function reads():Array<{unit:String, query:FactQuery, key:String, answer:String}> {
		var rows = [];
		for (unit => entries in unitEntries)
			for (question => answer in entries) {
				var tab = question.indexOf("\t");
				var query:FactQuery = cast question.substr(0, tab);
				if (query != OutputFile)
					rows.push({unit: unit, query: query, key: question.substr(tab + 1), answer: answer});
			}
		rows.sort((a, b) -> {
			var left = a.unit + "\t" + (a.query : String) + "\t" + a.key;
			var right = b.unit + "\t" + (b.query : String) + "\t" + b.key;
			return left < right ? -1 : (left > right ? 1 : 0);
		});
		return rows;
	}

	/**
		Called by `EffectLedger` for every effect. A cache that keeps a value computed while it recorded an
		effect would drop the effect on a hit, so closing such a frame with `keep` is an internal compiler
		error. Checked only while frames are tracked (`-D reflaxe_rust_facts_log`), as the order test runs.
	**/
	public static inline function noteEffect():Void {
		if (enabled && frames.length > 0)
			framesWithEffect = frames.length;
	}

	/**
		Stops recording until the matching `unmute`. Only for whole-program values whose answers can stop
		the build but cannot change its output (a fail-closed internal check): a compilation that stops
		with an error is never reused, so those reads need no log entry. Calls nest.

		A muted section must not start a unit or open a cache frame: a frame filled there would save an
		incomplete read list and replay it on every hit. Both stop compilation with an internal compiler
		error, and so do a unit that starts while muted (an `unmute` was skipped) and an `unmute` without
		a `mute`.
	**/
	public static inline function mute():Void {
		if (enabled)
			muted++;
	}

	public static inline function unmute():Void {
		if (enabled)
			unmuteEnabled();
	}

	static function unmuteEnabled():Void {
		if (muted == 0)
			Context.error("internal compiler error: whole-program read log `unmute` without a matching `mute`", Context.currentPos());
		muted--;
	}

	/** Starts recording for one lowered declaration, for example `beginUnit("class", "pack.Name")`. **/
	public static inline function beginUnit(kind:String, key:String):Void {
		if (enabled)
			beginUnitEnabled(kind + ":" + key);
	}

	static function beginUnitEnabled(unit:String):Void {
		// A frame still open here was left by a computation that did not reach `closeFrame`; it would
		// collect this unit's reads into an unrelated cached value.
		if (frames.length > 0)
			Context.error('internal compiler error: whole-program read log has ${frames.length} cache frame(s) open when unit `$unit` starts',
				Context.currentPos());
		if (muted > 0)
			Context.error('internal compiler error: whole-program read log is muted when unit `$unit` starts', Context.currentPos());
		if (paused)
			Context.error('internal compiler error: whole-program read log is paused when unit `$unit` starts', Context.currentPos());
		currentUnit = unit;
	}

	public static inline function endUnit():Void {
		currentUnit = null;
	}

	/**
		Notes the file the current unit writes, as an `output-file` entry. It is not a whole-program
		question, so the changed-answer check does not apply.
	**/
	public static inline function recordOutputFile(path:String):Void {
		if (enabled && currentUnit != null)
			entriesOf(currentUnit).set((FactQuery.OutputFile : String) + "\t-", path);
	}

	static function entriesOf(unit:String):Map<String, String> {
		var entries = unitEntries.get(unit);
		if (entries == null) {
			entries = [];
			unitEntries.set(unit, entries);
		}
		return entries;
	}

	/** Records the answer lowering acted on. Call it after any index or cache lookup. **/
	public static inline function record(query:FactQuery, key:String, answer:String):Void {
		if (enabled)
			recordEnabled(query, key, answer);
	}

	/**
		Starts collecting the reads of a value a shared cache is about to compute. Returns the token for
		`closeFrame`; `-1` when recording is off.
	**/
	public static inline function openFrame():Int {
		return enabled ? openFrameEnabled() : -1;
	}

	/**
		Ends the frame `openFrame` returned, and any frame left open inside it. When `keep` is true the
		cache stored the value, and the frame's reads are saved under `cache` and `key` for `useSaved`.
		Call it on every path after the computation, cached or not.
	**/
	public static inline function closeFrame(token:Int, cache:String, key:String, keep:Bool):Void {
		if (token >= 0)
			closeFrameEnabled(token, keep ? cache + "\n" + key : null);
	}

	/**
		Call on a cache hit, as `if (cached != null && FactReadLog.useSaved("cache", key)) return cached;`.
		Records the reads saved with the value again, as if it were computed now, and returns true. Under
		`-D reflaxe_rust_facts_no_memo` it returns false, so the caller computes the value again; a test
		compares that build with the normal one to find reads a cache hides, including caches that are
		filled before lowering starts, which module order cannot reveal.
	**/
	public static inline function useSaved(cache:String, key:String):Bool {
		return recomputeAll ? false : (enabled ? replaySavedEnabled(cache + "\n" + key) : true);
	}

	static function openFrameEnabled():Int {
		if (muted > 0)
			Context.error("internal compiler error: whole-program read log opened a cache frame while muted", Context.currentPos());
		frames.push([]);
		return frames.length - 1;
	}

	static function closeFrameEnabled(token:Int, savedKey:Null<String>):Void {
		// Frames close innermost first, so a token past the stack means a frame was closed twice or out of
		// order; the cache would then keep a value whose reads were not saved.
		if (token >= frames.length)
			Context.error('internal compiler error: whole-program read log closed cache frame $token, but only ${frames.length} are open',
				Context.currentPos());
		var reads = frames[token];
		frames.resize(token);
		var hadEffect = token < framesWithEffect;
		if (framesWithEffect > token)
			framesWithEffect = token;
		if (savedKey != null && hadEffect)
			Context.error("internal compiler error: cache `" + savedKey.split("\n")[0] + "` kept a value whose computation recorded an effect; "
				+ "a cache hit would drop the effect. Please report this", Context.currentPos());
		if (savedKey != null)
			savedReads.set(savedKey, reads);
	}

	static function replaySavedEnabled(savedKey:String):Bool {
		var reads = savedReads.get(savedKey);
		if (reads != null)
			for (read in reads)
				recordEnabled(read.query, read.key, read.answer);
		return true;
	}

	static function recordEnabled(query:FactQuery, key:String, answer:String):Void {
		if (muted > 0)
			return;
		if (frames.length > 0) {
			var read:FactRead = {query: query, key: key, answer: answer};
			for (frame in frames)
				frame.push(read);
		}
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
		entriesOf(currentUnit).set(question, answer);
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

/** One recorded read, kept in a frame or saved with a cached value. **/
private typedef FactRead = {
	final query:FactQuery;
	final key:String;
	final answer:String;
}
#end
