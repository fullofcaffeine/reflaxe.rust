package reflaxe.rust.incremental;

#if macro
import reflaxe.rust.analyze.RepresentationUnitSummary;
import reflaxe.rust.incremental.StartupCache;

/**
	Keeps each unit's representation analysis between compile-server requests (incremental generation
	step 9c, haxe_rust-cddt.17; design in docs/incremental-generation.md section 3.5).

	Why
	- Representation analysis walks every typed body of the program before any class is lowered, about
	  2.5 s on codex-hxrust. Since step 9a each class, abstract implementation and enum scans into a
	  summary of its own (`RepresentationUnitSummary`), so a warm request only scans the units whose
	  summary no longer holds, and `merge`s the rest as before.

	What
	- A `StartupCache` named `analysis` (read-log units `analysis:class:<module>|<path>`), with the rules,
	  two-level saving and check of every start-up cache. A unit's side effect is a late struct rejection
	  (`onInferredStructCrossing`), which a saved summary cannot repeat.
	- `substituteHeld`, under `-D reflaxe_rust_incremental_check`: the snapshot merged with the saved
	  summaries that held must equal the snapshot merged from fresh scans.
**/
class AnalysisCache {
	@:persistent public static var cache(default, null):StartupCache<RepresentationUnitSummary> = StartupCaches.register(new StartupCache("analysis",
		"representation analysis", (summary:RepresentationUnitSummary) -> summary.describeFull(), "raised a late struct rejection"));

	/**
		Under the check define: `summaries` with every fresh summary whose saved entry held replaced by the
		saved one, to merge and compare with the snapshot of fresh scans. Null when nothing held.
	**/
	public static function substituteHeld(summaries:Array<RepresentationUnitSummary>):Null<Array<RepresentationUnitSummary>> {
		var held = cache.heldSummaries();
		if (!UnitCache.checking || held.length == 0)
			return null;
		var savedByKey:Map<String, RepresentationUnitSummary> = [];
		for (saved in held)
			savedByKey.set(saved.key, saved);
		return [for (summary in summaries) savedByKey.exists(summary.key) ? savedByKey.get(summary.key) : summary];
	}
}
#end
