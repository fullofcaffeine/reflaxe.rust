#if macro
import reflaxe.rust.facts.FactQuery;
import reflaxe.rust.facts.FactReadLog;

/**
	Pins the behavior of `FactReadLog` without compiling a program.

	Why
	- Incremental generation will trust this log to say which whole-program answers a class depends on.
	  Its rules (what counts as one entry, what is dropped, when compilation must stop) need a direct test.

	What
	- `run()` records into two units and prints the dump: a repeated question is one entry, a question
	  asked outside a unit is dropped, and two units may share a question.
	- Memo frames: a value computed outside any unit saves its reads, including those of a nested
	  value; units that hit the cache get those reads; an inner frame left open is closed by its outer
	  frame; a value not kept by its cache saves nothing. In recompute mode (`-D reflaxe_rust_facts_no_memo`)
	  a hit is refused and replays nothing.
	- `mute`/`unmute` drop reads from units and frames, and nest.
	- After `reset(false, false)` nothing is recorded, and a cache hit is still used.
	- With `-D facts_contract_conflict`, a second unit gets a different answer to the same question, and
	  with `-D facts_contract_conflict_same_unit` the same unit does; both must stop compilation with an
	  internal compiler error. So must a unit that starts with a cache frame open
	  (`-D facts_contract_open_frame`), a frame closed twice (`-D facts_contract_stale_frame`), a unit
	  that starts while muted (`-D facts_contract_muted_unit`), a frame opened while muted
	  (`-D facts_contract_muted_frame`), an `unmute` without a `mute` (`-D facts_contract_unmute_underflow`),
	  a unit that starts while paused (`-D facts_contract_paused_unit`), `pause` with a cache frame
	  open (`-D facts_contract_paused_in_frame`) and `pause` twice (`-D facts_contract_paused_twice`).
	- `pause`/`resume` keep reads out of the unit in between, a value cached while paused replays its
	  reads on a later hit, and `reads()` lists the recorded rows.

	How
	- Runs as an initialization macro; `test/scripts/facts-read-log.test.js` compares its output.
**/
class FactReadLogContract {
	public static function run():Void {
		FactReadLog.reset(true, false);
		FactReadLog.record(ClassHasSubclass, "outside.Unit", "1");
		FactReadLog.beginUnit("class", "pack.A");
		FactReadLog.record(ClassHasSubclass, "pack.Base", "1");
		FactReadLog.record(ClassHasSubclass, "pack.Base", "1");
		FactReadLog.record(DynamicFieldName, "label", "0");
		FactReadLog.endUnit();
		FactReadLog.record(CrateVisibleField, "after.End#field", "1");
		FactReadLog.beginUnit("enum", "pack.E");
		FactReadLog.record(ClassHasSubclass, "pack.Base", "1");
		FactReadLog.record(ChildModules, "pack::e", "");
		FactReadLog.endUnit();
		Sys.print(FactReadLog.dump());
		Sys.println("--");

		FactReadLog.reset(true, false);
		var outer = FactReadLog.openFrame();
		FactReadLog.record(ClassHasSubclass, "memo.Outer", "1");
		var inner = FactReadLog.openFrame();
		FactReadLog.record(StoredField, "memo.Inner::x", "0");
		FactReadLog.closeFrame(inner, "test-cache", "inner", true);
		FactReadLog.openFrame(); // left open: closing `outer` must close it too
		FactReadLog.record(DynamicFieldName, "leaked", "1");
		FactReadLog.closeFrame(outer, "test-cache", "outer", true);
		var dropped = FactReadLog.openFrame();
		FactReadLog.record(ChildModules, "memo::dropped", "x");
		FactReadLog.closeFrame(dropped, "test-cache", "dropped", false);
		FactReadLog.beginUnit("class", "memo.UsesOuter");
		Sys.println("uses saved value: " + FactReadLog.useSaved("test-cache", "outer"));
		FactReadLog.endUnit();
		FactReadLog.beginUnit("class", "memo.UsesInner");
		FactReadLog.useSaved("test-cache", "inner");
		FactReadLog.useSaved("test-cache", "dropped");
		FactReadLog.endUnit();
		Sys.print(FactReadLog.dump());
		Sys.println("--");

		// -D reflaxe_rust_facts_no_memo: a cache hit is refused and replays nothing; the caller recomputes.
		FactReadLog.reset(true, true);
		var saved = FactReadLog.openFrame();
		FactReadLog.record(ClassHasSubclass, "memo.Outer", "1");
		FactReadLog.closeFrame(saved, "test-cache", "outer", true);
		FactReadLog.beginUnit("class", "memo.Recomputes");
		Sys.println("recompute uses saved value: " + FactReadLog.useSaved("test-cache", "outer"));
		FactReadLog.endUnit();
		Sys.println("recompute entries: " + FactReadLog.dump().length);
		Sys.println("--");

		// mute/unmute: reads inside are dropped from units and frames; calls nest.
		FactReadLog.reset(true, false);
		var mutedFrame = FactReadLog.openFrame();
		FactReadLog.mute();
		FactReadLog.record(StructKind, "mute.Hidden", "copy");
		FactReadLog.mute();
		FactReadLog.unmute();
		FactReadLog.record(StructKind, "mute.StillHidden", "copy");
		FactReadLog.unmute();
		FactReadLog.record(StructKind, "mute.Shown", "0");
		FactReadLog.closeFrame(mutedFrame, "test-cache", "muted", true);
		FactReadLog.beginUnit("class", "mute.Unit");
		FactReadLog.mute();
		FactReadLog.record(StructKind, "mute.UnitHidden", "copy");
		FactReadLog.unmute();
		FactReadLog.record(StructKind, "mute.UnitShown", "0");
		FactReadLog.endUnit();
		FactReadLog.beginUnit("class", "mute.Replays");
		FactReadLog.useSaved("test-cache", "muted");
		FactReadLog.endUnit();
		Sys.print(FactReadLog.dump());
		Sys.println("--");

		FactReadLog.reset(false, false);
		FactReadLog.beginUnit("class", "pack.Off");
		FactReadLog.record(ClassHasSubclass, "pack.Base", "0");
		FactReadLog.endUnit();
		Sys.println("disabled entries: " + FactReadLog.dump().length + ", uses saved value: " + FactReadLog.useSaved("test-cache", "outer"));
		Sys.println("--");

		// `pause` keeps reads out of the unit until `resume`; the self-check re-asks questions this way. A
		// value cached while paused still saves its reads, and a later hit replays them into its unit.
		FactReadLog.reset(true, false);
		FactReadLog.beginUnit("class", "pause.Unit");
		FactReadLog.pause();
		FactReadLog.record(Shape, "pause.Hidden", "1");
		var pausedFrame = FactReadLog.openFrame();
		FactReadLog.record(Shape, "pause.Cached", "1");
		FactReadLog.closeFrame(pausedFrame, "test-cache", "paused", true);
		FactReadLog.resume();
		FactReadLog.record(Shape, "pause.Shown", "1");
		FactReadLog.endUnit();
		FactReadLog.beginUnit("class", "pause.Later");
		FactReadLog.useSaved("test-cache", "paused");
		FactReadLog.endUnit();
		Sys.print(FactReadLog.dump());
		Sys.println("reads: " + [for (row in FactReadLog.reads()) row.unit + " " + row.key].join(", "));

		if (haxe.macro.Context.defined("facts_contract_conflict")) {
			FactReadLog.reset(true, false);
			FactReadLog.beginUnit("class", "pack.A");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "1");
			FactReadLog.endUnit();
			FactReadLog.beginUnit("class", "pack.B");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "0");
			FactReadLog.endUnit();
			Sys.println("conflict not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_open_frame")) {
			FactReadLog.reset(true, false);
			FactReadLog.openFrame();
			FactReadLog.beginUnit("class", "pack.Late");
			Sys.println("open frame not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_stale_frame")) {
			FactReadLog.reset(true, false);
			var frame = FactReadLog.openFrame();
			FactReadLog.closeFrame(frame, "test-cache", "twice", true);
			FactReadLog.closeFrame(frame, "test-cache", "twice", true);
			Sys.println("stale frame not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_muted_unit")) {
			FactReadLog.reset(true, false);
			FactReadLog.mute();
			FactReadLog.beginUnit("class", "pack.Muted");
			Sys.println("muted unit not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_muted_frame")) {
			FactReadLog.reset(true, false);
			FactReadLog.mute();
			FactReadLog.openFrame();
			Sys.println("muted frame not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_paused_unit")) {
			FactReadLog.reset(true, false);
			FactReadLog.pause();
			FactReadLog.beginUnit("class", "pack.Paused");
			Sys.println("paused unit not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_paused_in_frame")) {
			FactReadLog.reset(true, false);
			FactReadLog.openFrame();
			FactReadLog.pause();
			Sys.println("paused in frame not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_paused_twice")) {
			FactReadLog.reset(true, false);
			FactReadLog.pause();
			FactReadLog.pause();
			Sys.println("paused twice not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_unmute_underflow")) {
			FactReadLog.reset(true, false);
			FactReadLog.unmute();
			Sys.println("unmute underflow not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_conflict_same_unit")) {
			FactReadLog.reset(true, false);
			FactReadLog.beginUnit("class", "pack.A");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "1");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "0");
			FactReadLog.endUnit();
			Sys.println("conflict not reported");
		}
	}
}
#end
