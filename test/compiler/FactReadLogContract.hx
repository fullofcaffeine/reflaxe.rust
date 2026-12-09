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
	- After `reset(false)` nothing is recorded.
	- With `-D facts_contract_conflict`, a second unit gets a different answer to the same question, and
	  with `-D facts_contract_conflict_same_unit` the same unit does; both must stop compilation with an
	  internal compiler error.

	How
	- Runs as an initialization macro; `test/scripts/facts-read-log.test.js` compares its output.
**/
class FactReadLogContract {
	public static function run():Void {
		FactReadLog.reset(true);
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

		FactReadLog.reset(false);
		FactReadLog.beginUnit("class", "pack.Off");
		FactReadLog.record(ClassHasSubclass, "pack.Base", "0");
		FactReadLog.endUnit();
		Sys.println("disabled entries: " + FactReadLog.dump().length);

		if (haxe.macro.Context.defined("facts_contract_conflict")) {
			FactReadLog.reset(true);
			FactReadLog.beginUnit("class", "pack.A");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "1");
			FactReadLog.endUnit();
			FactReadLog.beginUnit("class", "pack.B");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "0");
			FactReadLog.endUnit();
			Sys.println("conflict not reported");
		}
		if (haxe.macro.Context.defined("facts_contract_conflict_same_unit")) {
			FactReadLog.reset(true);
			FactReadLog.beginUnit("class", "pack.A");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "1");
			FactReadLog.record(ClassHasSubclass, "pack.Base", "0");
			FactReadLog.endUnit();
			Sys.println("conflict not reported");
		}
	}
}
#end
