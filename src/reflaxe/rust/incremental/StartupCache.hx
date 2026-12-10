package reflaxe.rust.incremental;

#if macro
import haxe.macro.Context;
import haxe.macro.Type.BaseType;
import reflaxe.rust.facts.FactQuery;
import reflaxe.rust.facts.FactReadLog;

/** One unit's saved result of a start-up pass (`StartupCache`). **/
typedef SavedStartupUnit<T> = {
	/** The typing mark of the class or enum the result was saved from (`UnitCache.tokenOf`). **/
	var token:String;

	/** The whole-program questions the unit's pass asked: `query<TAB>key` to answer (`FactReadLog`). **/
	var reads:Map<String, String>;

	var summary:T;

	/** False when the pass raised a side effect for this unit that a saved result cannot repeat. **/
	var reusable:Bool;
}

/** What `UnitCache` calls on every start-up cache, whatever its summary type. **/
interface StartupCacheHooks {
	function beginRequest(keep:Bool):Void;
	function commit():Void;
	function forget():Void;
	function logLines():Array<String>;
}

/**
	Keeps one start-up pass's per-unit results between compile-server requests (incremental generation
	steps 9b and 9c; docs/incremental-generation.md sections 3.5 and 3.6).

	Why
	- Representation analysis (9c), the borrow-region check and the other start-up passes (9b) walk every
	  typed body of the program before any class is lowered. Each produces a result per class, abstract
	  implementation or enum, so a warm request only needs to run the pass for units whose result no
	  longer holds. The rules and the bookkeeping are the same for every pass; this class holds them once.

	What
	- On under the incremental defines (`UnitCache.enabled`), emptied with `UnitCache`'s build key.
	- `lookup` returns a saved result instead of running the pass when:
	  1. the unit's class or enum carries the typing mark the result was saved with (Haxe types a module
	     again when a module it depends on changes);
	  2. every question the pass recorded in the unit's read-log unit (`<name>:<summary key>`) gets the
	     same answer now; `shape` covers fields that dead-code elimination removed;
	  3. the pass raised no side effect for the unit that a saved result cannot repeat (`stage`'s
	     `rejected`).
	  The caller passes `neverReuse` for abstract implementations and `@:generic` instances, which Haxe
	  builds without the build hook.
	- `-D reflaxe_rust_incremental_check`: every unit is run, and when its saved result held, the fresh one
	  must describe the same result and reads (`stage`). A difference stops the build with an internal
	  compiler error and empties every start-up cache.
	- `logLines`: one `<name>:<unit>` line per unit for `incremental_log.txt`.

	How
	- Two levels. `staged` holds this request's results; a later pass of the same request (the inference
	  loop) looks there first. `entries` replaces it only when the output is complete (`commit`), so a
	  failed request keeps the previous results.
	- Each pass keeps its cache in a `@:persistent` static of its own and registers it with
	  `StartupCaches.register`, so `UnitCache` reaches every cache without knowing its summary type.
	- A summary may hold compiler class instances; the build key's compiler fingerprint empties every
	  cache before one made by other compiler code is read.
**/
class StartupCache<T> implements StartupCacheHooks {
	/** The pass's name: the prefix of its read-log units and log lines, for example `analysis`. **/
	public final name:String;

	/** What the pass computes, in words, for the check's error message. **/
	final label:String;

	/** A summary as text, for the check's comparison of a saved result with a fresh one. **/
	final describe:T->String;

	/** The verdict of a unit whose pass raised a side effect (rule 3), for example "raised a late struct rejection". **/
	final sideEffect:String;

	var entries:Map<String, SavedStartupUnit<T>> = [];

	/** This request's results, by unit; a later pass of the same request replaces a unit's entry. **/
	var staged:Map<String, SavedStartupUnit<T>> = [];

	/** The last verdict of every unit `lookup` saw in this request. **/
	var verdicts:Map<String, String> = [];

	/** Under the check define: the saved entries that held in this request's last pass, by unit. **/
	var held:Map<String, SavedStartupUnit<T>> = [];

	/** Units `lookup` found untracked in the current pass; `stage` saves nothing for them. **/
	var untracked:Map<String, Bool> = [];

	public function new(name:String, label:String, describe:T->String, sideEffect:String = "raised a side effect") {
		this.name = name;
		this.label = label;
		this.describe = describe;
		this.sideEffect = sideEffect;
	}

	/** The summary key of a class unit: `class:<module>|<pack.Name>` (`.Name`-less for a top-level class). **/
	public static function classUnitKey(classType:haxe.macro.Type.ClassType):String {
		return "class:" + classType.module + "|" + (classType.pack.length == 0 ? classType.name : classType.pack.join(".") + "." + classType.name);
	}

	/** The read-log unit and cache key of a unit, for example `analysis:class:pack.Module|pack.Name`. **/
	public inline function unitName(key:String):String
		return name + ":" + key;

	public function beginRequest(keep:Bool):Void {
		if (!keep)
			entries = [];
		staged = [];
		verdicts = [];
		held = [];
		untracked = [];
	}

	/**
		Before a unit's pass runs: the saved result to use instead, or null to run it. Records the unit's
		verdict. Under the check define it always returns null, and keeps a saved entry that held for `stage`.
	**/
	public function lookup(unit:String, type:BaseType, neverReuse:Bool):Null<SavedStartupUnit<T>> {
		if (!UnitCache.enabled)
			return null;
		var token = UnitCache.tokenOf(type);
		var fromThisRequest = staged.get(unit);
		var saved = fromThisRequest != null ? fromThisRequest : entries.get(unit);
		var verdict = if (neverReuse || token == null) "not tracked" else if (saved == null) "no entry" else if (saved.token != token)
			"re-typed" else if (!saved.reusable) sideEffect else readsVerdict(saved.reads);
		if (verdict == "not tracked")
			untracked.set(unit, true);
		else
			untracked.remove(unit);
		held.remove(unit);
		if (verdict != "reusable") {
			verdicts.set(unit, verdict);
			return null;
		}
		// A result staged by this request's previous pass keeps that pass's verdict in the log, so the log
		// says why the unit ran in this request rather than "reused".
		var keepVerdict = fromThisRequest != null && verdicts.exists(unit);
		if (UnitCache.checking) {
			if (!keepVerdict)
				verdicts.set(unit, "reusable");
			held.set(unit, saved);
			return null;
		}
		if (!keepVerdict)
			verdicts.set(unit, "reused");
		return saved;
	}

	function readsVerdict(reads:Map<String, String>):String {
		// A pass that reads no whole-program fact (the after-typing capture) needs no answers; it runs
		// before `onCompileStart` sets them.
		if (!reads.keys().hasNext())
			return "reusable";
		var answer = StartupCaches.answer;
		if (answer == null)
			return "no answers";
		var questions = [for (question in reads.keys()) question];
		questions.sort(compare);
		// Asking again must not add reads to the unit being run.
		FactReadLog.pause();
		var verdict = "reusable";
		for (question in questions) {
			var tab = question.indexOf("\t");
			var now = answer(cast question.substr(0, tab), question.substr(tab + 1));
			var saved = reads.get(question);
			if (now == null) {
				verdict = "read has no answer: " + readable(question);
				break;
			}
			if (now != saved) {
				verdict = "read changed: " + readable(question) + " was `" + saved + "`, now `" + now + "`";
				break;
			}
		}
		FactReadLog.resume();
		return verdict;
	}

	/**
		After a unit's pass ran or its saved result was used: keeps the result and reads for a later pass of
		this request and for `commit`. Under the check define, compares a fresh result with the saved entry
		that held. `rejected`: the pass raised a side effect for this unit (rule 3).
	**/
	public function stage(unit:String, type:BaseType, summary:T, reads:Map<String, String>, rejected:Bool):Void {
		if (!UnitCache.enabled || untracked.exists(unit))
			return;
		var token = UnitCache.tokenOf(type);
		if (token == null)
			return;
		var saved = held.get(unit);
		if (saved != null) {
			var expected = describe(saved.summary) + "\n" + describeReads(saved.reads);
			var actual = describe(summary) + "\n" + describeReads(reads);
			if (expected != actual) {
				StartupCaches.forget();
				Context.error("internal compiler error: the saved " + label + " of `" + unit + "` differs from a fresh run "
					+ "(-D reflaxe_rust_incremental_check): " + firstDifferentLine(expected, actual), Context.currentPos());
			}
		}
		staged.set(unit, {
			token: token,
			reads: reads,
			summary: summary,
			reusable: !rejected
		});
	}

	/** Under the check define: the saved results that held in the current pass, by unit. **/
	public function heldSummaries():Array<T> {
		return [for (saved in held) saved.summary];
	}

	public function forget():Void {
		entries = [];
	}

	public function commit():Void {
		entries = staged;
	}

	public function logLines():Array<String> {
		return [for (unit => verdict in verdicts) unit + "\t" + verdict];
	}

	static function describeReads(reads:Map<String, String>):String {
		var lines = [for (question => answer in reads) "read " + readable(question) + " = " + answer];
		lines.sort(compare);
		return lines.join("\n");
	}

	static function readable(text:String):String {
		return text.split("\t").join(" ").split("\u0000").join("|");
	}

	/** The first line where two descriptions differ, for an internal-error message. **/
	public static function firstDifferentLine(expected:String, actual:String):String {
		var before = expected.split("\n");
		var after = actual.split("\n");
		var count = before.length > after.length ? before.length : after.length;
		for (index in 0...count) {
			var old = index < before.length ? before[index] : "(nothing)";
			var now = index < after.length ? after[index] : "(nothing)";
			if (old != now)
				return "line " + (index + 1) + ": saved `" + old + "`, fresh `" + now + "`";
		}
		return "no line differs";
	}

	static inline function compare(left:String, right:String):Int
		return left < right ? -1 : (left > right ? 1 : 0);
}

/** Every start-up cache, for `UnitCache`, and the answer function their checks use. **/
class StartupCaches {
	@:persistent static var registered:Array<StartupCacheHooks> = [];

	/** Answers a logged question by key (`RustCompiler.answerFact`); set at the start of `onCompileStart`. **/
	public static var answer:Null<(FactQuery, String) -> Null<String>> = null;

	/** Adds a pass's cache; call it from the initializer of the pass's `@:persistent` static. **/
	public static function register<T>(cache:StartupCache<T>):StartupCache<T> {
		registered.push(cache);
		return cache;
	}

	/** `UnitCache.install`, at the start of every request: `keep` is false when the build key changed. **/
	public static function beginRequest(keep:Bool):Void {
		answer = null;
		for (cache in registered)
			cache.beginRequest(keep);
	}

	/** `UnitCache.commit`, when the output is complete: each request's results become the saved ones. **/
	public static function commit():Void {
		for (cache in registered)
			cache.commit();
	}

	/** After a failed incremental check: no saved result of any pass is trusted by the next request. **/
	public static function forget():Void {
		for (cache in registered)
			cache.forget();
	}

	public static function logLines():Array<String> {
		var lines:Array<String> = [];
		for (cache in registered)
			lines = lines.concat(cache.logLines());
		return lines;
	}
}
#end
