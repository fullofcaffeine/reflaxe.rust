import haxe.macro.Context;
import reflaxe.rust.facts.EffectLedger;
import reflaxe.rust.facts.FactReadLog;

/**
	Contract for `EffectLedger.warning` and the cached-effect rule (incremental generation step 8d-3b).

	Why / What / How
	- Step 10 raises a reused unit's warnings again from its record, so each unit must record the warnings
	  it meets, even when Haxe shows a `once` warning only for the first unit.
	- `run` raises warnings in two units and outside any unit, prints the ledger dump, and checks that a
	  forgotten `warning` kind records nothing. `test/scripts/effect-ledger.test.js` checks the dump and
	  how many times Haxe showed each message.
	- A cache that keeps a value whose computation recorded an effect would drop the effect on a hit.
	  `run` checks the frames that are allowed; `keepFrameWithEffect` must stop with an internal error.
**/
class EffectLedgerWarningContract {
	static final pos = Context.makePosition({file: "test/compiler/EffectLedgerWarningContract.hx", min: 0, max: 6});

	public static function run():Void {
		EffectLedger.reset(true, null);
		EffectLedger.beginUnit("class", "A");
		EffectLedger.warning("contract once warning", pos, "contract-once");
		EffectLedger.warning("contract once warning", pos, "contract-once");
		EffectLedger.warning("contract plain warning", pos);
		EffectLedger.endUnit();
		EffectLedger.beginUnit("class", "B");
		EffectLedger.warning("contract once warning", pos, "contract-once");
		EffectLedger.endUnit();
		EffectLedger.warning("contract outside warning", pos);
		Sys.print(EffectLedger.dump());

		EffectLedger.reset(true, "warning");
		EffectLedger.beginUnit("class", "C");
		EffectLedger.warning("contract forgotten warning", pos);
		EffectLedger.endUnit();
		if (EffectLedger.dump() != "")
			throw "a forgotten `warning` kind must record nothing";

		FactReadLog.reset(true, false);
		EffectLedger.reset(false, null);
		EffectLedger.beginUnit("class", "D");
		var dropped = FactReadLog.openFrame();
		EffectLedger.add(UsedModule, "contract.Module");
		FactReadLog.closeFrame(dropped, "contract", "not kept", false);
		var later = FactReadLog.openFrame();
		FactReadLog.closeFrame(later, "contract", "opened after the effect", true);
		// An inner frame left open is closed with its outer frame; neither is kept, and the next frame is clean.
		var outer = FactReadLog.openFrame();
		FactReadLog.openFrame();
		EffectLedger.add(UsedModule, "contract.Module");
		FactReadLog.closeFrame(outer, "contract", "outer not kept", false);
		var afterNested = FactReadLog.openFrame();
		FactReadLog.closeFrame(afterNested, "contract", "opened after the nested frames", true);
		EffectLedger.endUnit();
		FactReadLog.reset(false, false);
		Sys.println("frames-ok");
	}

	/** An outer frame that saw an effect inside an inner one must not be kept. **/
	public static function keepFrameWithEffect():Void {
		FactReadLog.reset(true, false);
		EffectLedger.reset(false, null);
		EffectLedger.beginUnit("class", "E");
		var outer = FactReadLog.openFrame();
		var inner = FactReadLog.openFrame();
		EffectLedger.add(UsedModule, "contract.Module");
		FactReadLog.closeFrame(inner, "contract", "inner", false);
		FactReadLog.closeFrame(outer, "contract", "outer", true);
	}
}
