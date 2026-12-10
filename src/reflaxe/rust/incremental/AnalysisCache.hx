package reflaxe.rust.incremental;

#if macro
import haxe.macro.Context;
import haxe.macro.Type.BaseType;
import reflaxe.rust.analyze.RepresentationUnitSummary;
import reflaxe.rust.facts.FactQuery;
import reflaxe.rust.facts.FactReadLog;

/** One unit's saved representation analysis (`AnalysisCache`). **/
typedef SavedAnalysis = {
	/** The typing mark of the class or enum the summary was saved from (`UnitCache.markTyped`). **/
	var token:String;

	/** The whole-program questions the scan asked: `query<TAB>key` to answer (`FactReadLog`). **/
	var reads:Map<String, String>;

	var summary:RepresentationUnitSummary;

	/** False when the scan raised a late struct rejection, a side effect a saved summary cannot repeat. **/
	var reusable:Bool;
}

/**
	Keeps each unit's representation analysis between compile-server requests (incremental generation
	step 9c, haxe_rust-cddt.17; design in docs/incremental-generation.md section 3.5).

	Why
	- Representation analysis walks every typed body of the program before any class is lowered, about
	  2.5 s on codex-hxrust. Since step 9a each class, abstract implementation and enum scans into a
	  summary of its own (`RepresentationUnitSummary`), so a warm request only needs to scan the units
	  whose summary no longer holds, and `merge` the rest as before.

	What
	- On under the incremental defines (`UnitCache.enabled`), with `UnitCache`'s build key.
	- A saved summary is used instead of a scan (`lookup`) when:
	  1. the unit's class or enum carries the typing mark the summary was saved with. Haxe types a module
	     again when a module it depends on changes, which covers what the scan reads from other classes'
	     code (default expressions, static constant initializers, inlined bodies, supertypes);
	  2. every question the scan recorded in read-log unit `analysis:<summary key>` gets the same
	     answer now (`shape` covers fields that dead-code elimination removed);
	  3. the scan raised no late struct rejection.
	  Abstract implementations and `@:generic` instances are never reused: Haxe builds them without the
	  build hook, so they carry no mark, and the caller passes `neverReuse` for them as well.
	- `-D reflaxe_rust_incremental_check`: every unit is scanned, and when its saved summary held, the fresh
	  one must describe exactly the same findings and reads (`stage`), and the snapshot merged with the
	  saved summaries must equal the one merged from fresh scans (`substituteHeld`). A difference stops the
	  build with an internal compiler error.
	- `logLines` adds one `analysis:<unit>` line per scanned or reused unit to `incremental_log.txt`.

	How
	- Two levels. `staged` holds this request's summaries: the inference loop's later passes look there
	  first, so after a late rejection only the units whose reads changed, or that raised it, are scanned
	  again. `entries` is `@:persistent` and is replaced by `staged` only when the output is complete
	  (`commit`), so a failed request keeps the previous summaries.
	- A summary holds compiler class instances (decisions, crossings), not only strings and maps; the
	  build key's compiler fingerprint empties `entries` before one made by other compiler code is read.
**/
class AnalysisCache {
	@:persistent static var entries:Map<String, SavedAnalysis> = [];

	/** This request's summaries, by unit; a later inference pass replaces a unit's entry. **/
	static var staged:Map<String, SavedAnalysis> = [];

	/** The last verdict of every unit `lookup` saw in this request. **/
	static var verdicts:Map<String, String> = [];

	/** Under the check define: the saved entries that held in this request's last pass, by unit. **/
	static var held:Map<String, SavedAnalysis> = [];

	/** Units `lookup` found untracked in the current pass; `stage` saves nothing for them. **/
	static var untracked:Map<String, Bool> = [];

	/** Answers a logged question by key (`RustCompiler.answerFact`); set before the analysis runs. **/
	public static var answer:Null<(FactQuery, String) -> Null<String>> = null;

	/** `UnitCache.install`, at the start of every request: `keep` is false when the build key changed. **/
	public static function beginRequest(keep:Bool):Void {
		if (!keep)
			entries = [];
		staged = [];
		verdicts = [];
		held = [];
		untracked = [];
		answer = null;
	}

	/**
		Before a unit is scanned: the saved summary to use instead, or null to scan. Records the unit's verdict.
		Under the check define it always returns null, and keeps a saved entry that held for `stage`.
	**/
	public static function lookup(unit:String, type:BaseType, neverReuse:Bool):Null<SavedAnalysis> {
		if (!UnitCache.enabled)
			return null;
		var token = UnitCache.tokenOf(type);
		var fromThisRequest = staged.get(unit);
		var saved = fromThisRequest != null ? fromThisRequest : entries.get(unit);
		var verdict = if (neverReuse || token == null) "not tracked" else if (saved == null) "no entry" else if (saved.token != token)
			"re-typed" else if (!saved.reusable) "raised a late struct rejection" else readsVerdict(saved.reads);
		if (verdict == "not tracked")
			untracked.set(unit, true);
		else
			untracked.remove(unit);
		held.remove(unit);
		if (verdict != "reusable") {
			verdicts.set(unit, verdict);
			return null;
		}
		// A summary staged by this request's previous inference pass keeps that pass's verdict in the log, so
		// the log says why the unit was scanned in this request rather than "reused".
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

	static function readsVerdict(reads:Map<String, String>):String {
		if (answer == null)
			return "no answers";
		var questions = [for (question in reads.keys()) question];
		questions.sort(compare);
		// Asking again must not add reads to the unit being scanned.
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
		After a unit was scanned or reused: keeps its summary and reads for the next inference pass and for
		`commit`. Under the check define, compares a fresh scan with the saved entry that held.
	**/
	public static function stage(unit:String, type:BaseType, summary:RepresentationUnitSummary, reads:Map<String, String>, rejected:Bool):Void {
		if (!UnitCache.enabled || untracked.exists(unit))
			return;
		var token = UnitCache.tokenOf(type);
		if (token == null)
			return;
		var saved = held.get(unit);
		if (saved != null) {
			var expected = saved.summary.describeFull() + "\n" + describeReads(saved.reads);
			var actual = summary.describeFull() + "\n" + describeReads(reads);
			if (expected != actual) {
				entries = [];
				Context.error("internal compiler error: the saved representation analysis of `" + unit
					+ "` differs from a fresh scan (-D reflaxe_rust_incremental_check): " + RepresentationUnitSummary.firstDifferentLine(expected, actual),
					Context.currentPos());
			}
		}
		staged.set(unit, {
			token: token,
			reads: reads,
			summary: summary,
			reusable: !rejected
		});
	}

	/**
		Under the check define: `summaries` with every fresh summary whose saved entry held replaced by the
		saved one, to merge and compare with the snapshot of fresh scans. Null when nothing held.
	**/
	public static function substituteHeld(summaries:Array<RepresentationUnitSummary>):Null<Array<RepresentationUnitSummary>> {
		if (!UnitCache.checking || !held.keys().hasNext())
			return null;
		var savedByKey:Map<String, RepresentationUnitSummary> = [];
		for (saved in held)
			savedByKey.set(saved.summary.key, saved.summary);
		return [for (summary in summaries) savedByKey.exists(summary.key) ? savedByKey.get(summary.key) : summary];
	}

	/** After a failed incremental check: no saved summary is trusted by the next request. **/
	public static function forget():Void {
		entries = [];
	}

	/** `UnitCache.commit`, when the output is complete: this request's summaries become the saved ones. **/
	public static function commit():Void {
		if (!UnitCache.enabled)
			return;
		entries = staged;
	}

	/** One `unit<TAB>verdict` line per unit `lookup` saw, for `incremental_log.txt`. **/
	public static function logLines():Array<String> {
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

	static inline function compare(left:String, right:String):Int
		return left < right ? -1 : (left > right ? 1 : 0);
}
#end
