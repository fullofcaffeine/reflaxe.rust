package reflaxe.rust.facts;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;

/**
	The kinds of effect a lowered unit leaves for the end of the compilation.

	Counts are summed over units; values hold one string per unit and key.
**/
enum abstract EffectKind(String) to String {
	/** Count. Key: a module path the unit's typed code uses (drives hxrt features and the runtime plan). **/
	var UsedModule = "used-module";

	/** Count. Key: a module path used by a unit whose source file is application source. **/
	var AppUsedModule = "app-used-module";

	/** Count. Key: a saved owned local array (`RustSavedOwnedLocalArray.key`) the unit lowered as owned. **/
	var OwnedArray = "owned-array";

	/** Count. Key: `RustStructPolicy.classKey` of an inferred value struct the unit emitted (no leading dot for root classes). **/
	var ValueStruct = "value-struct";

	/** Count. Key: a compiler-generated Dynamic crossing fact (the audit lists each occurrence). **/
	var GeneratedCrossing = "generated-crossing";

	/**
		Count. Key: one use of a saved Dynamic crossing action, `RustSavedCrossingTracker.useKey`: the
		replay emission id (empty for an ordinary use), NUL, the saved action key. The dump shows NUL as `|`.
	**/
	var CrossingUse = "crossing-use";

	/** Count. Key: an optimizer metric id, recorded while lowering or by a print-time pass. **/
	var OptimizerApplied = "optimizer-applied";

	/** Count. Key: an optimizer skip reason id, recorded while lowering or by a print-time pass. **/
	var OptimizerSkipped = "optimizer-skipped";

	/** Count. Key: a Haxe module label whose metal-checked Rust kept raw expressions (`ERaw`); count: how many. **/
	var RawExpr = "raw-expr";

	/** Count. Key: the main class's key as in its unit name (`.Main` for a root class), recorded by the unit that emitted it. **/
	var Main = "main";

	/** Value. Key: `-`. Value: the generated file the unit writes, for example `src/a/b.rs`. **/
	var OutputFile = "output-file";

	/** Value. Key: a generated file the unit printed. Value: its UTF-8 byte length, `:`, its SHA-256. **/
	var Printed = "printed";

	/**
		Value. Key: a generated file the unit printed. Value: the file's JSON object in `rust-source-map.json`
		(`RustSourceMap.encodeFile`). A file printed by several units is recorded by the last of them.
	**/
	var SourceMap = "source-map";

	/** A warning the unit raised, kept in `UnitEffects.warnings` by `EffectLedger.warning`. Only for the dump and forget. **/
	var Warning = "warning";
}

/** The effects one unit recorded: counts and values by kind, then key, and its warnings in order. Plain data only (step 10 keeps it). **/
typedef UnitEffects = {
	var counts:Map<String, Map<String, Int>>;
	var values:Map<String, Map<String, String>>;
	var warnings:Array<UnitWarning>;
}

/**
	One warning a unit raised. `file`, `min` and `max` are exactly what `Context.getPosInfos` returned, so
	`Context.makePosition` rebuilds the position when step 10 raises it again.
**/
typedef UnitWarning = {
	var message:String;
	var file:String;
	var min:Int;
	var max:Int;
	/** Non-null: Haxe shows the warning only for the first unit in a compilation that meets this key. **/
	var once:Null<String>;
	/** True when the output iterator raised it while printing the unit, false while lowering. **/
	var printed:Bool;
}

/**
	What each lowered unit contributes to end-of-compile output (incremental generation step 8d).

	Why
	- Step 10 will reuse a class's saved Rust when Haxe did not type it again and its read log
	  (`FactReadLog`) still holds. Lowering a class also leaves effects that later output reads: the module
	  paths it uses (hxrt features and the runtime plan), optimizer counters, owned arrays, emitted value
	  structs, generated Dynamic crossing facts, the main class. Printing its Rust adds the print-time
	  passes' optimizer counters and raw-expression counts. A reused class must supply those without
	  being lowered or printed again, so they must be kept per unit.
	- This ledger holds them per unit, and end-of-compile output reads the merged totals. Nothing is reused
	  yet; the generated output is unchanged.

	What
	- `beginUnit`/`endUnit` bracket one lowered declaration, with the unit keys `FactReadLog` uses
	  (`class:pack.Name`, `enum:pack.Name`), plus `typedef:` and `abstract:` units for those hooks. The
	  output iterator opens the unit again while it transforms and prints that unit's Rust.
	- `add` counts an effect for the current unit and updates the per-kind total in the same call, so the
	  total is a sum and cannot depend on the order units were lowered in. `set` stores one value.
	- `total`, `sortedKeys` and `has` read the merged view. `dump()` lists every unit's effects, sorted.
	- An effect recorded outside any unit is an internal compiler error, in every build: a reused unit
	  could not supply it, so it would silently go missing under step 10.
	- `-D reflaxe_rust_effect_ledger_log` writes `effect_ledger.txt` (see `RustCompiler`).
	- `-D reflaxe_rust_effect_ledger_forget=<kind>` (test only) drops every effect of one kind, so a test can
	  show that each kind reaches output.

	How
	- Static, like `FactReadLog`: some writers have no compiler instance. `reset` runs at the start of every
	  compilation, which also keeps compile-server requests apart. Units hold only strings and numbers, so
	  step 10 can keep them in `@:persistent` storage.
**/
class EffectLedger {
	static var units:Map<String, UnitEffects> = [];
	static var totals:Map<String, Map<String, Int>> = [];
	static var currentUnit:Null<String> = null;
	/** Whether the open unit was opened by the output iterator (`beginUnit(..., true)`). **/
	static var printing = false;
	static var forgotten:Null<String> = null;
	static var shownOnce:Map<String, Bool> = [];
	static var requestWarnings:Array<UnitWarning> = [];

	/**
		True while the compiler asks read-log questions again at the end of a compilation
		(`RustCompiler.checkFactAnswers`). A warning raised then repeats one lowering already showed, so it
		is neither shown nor recorded; caches still learn that an effect happened.
	**/
	public static var warningsQuiet:Bool = false;

	/** Whether `-D reflaxe_rust_effect_ledger_log` is on, so the compiler writes `effect_ledger.txt`. **/
	public static var logging(default, null):Bool = false;

	static final knownKinds:Array<String> = [
		UsedModule, AppUsedModule, OwnedArray, ValueStruct, GeneratedCrossing, CrossingUse, OptimizerApplied, OptimizerSkipped, RawExpr, Main,
		OutputFile, Printed, SourceMap, Warning
	];

	/** Starts an empty ledger for this compilation. **/
	public static function reset(log:Bool, forgetKind:Null<String>):Void {
		warningsQuiet = false;
		if (forgetKind != null && knownKinds.indexOf(forgetKind) < 0)
			Context.error("-D reflaxe_rust_effect_ledger_forget=" + forgetKind + " names no effect kind; known kinds: " + knownKinds.join(", "),
				Context.currentPos());
		units = [];
		totals = [];
		currentUnit = null;
		logging = log;
		forgotten = forgetKind;
		shownOnce = [];
		requestWarnings = [];
	}

	/**
		Starts (or reopens) the unit `kind:key`, for example `beginUnit("class", "pack.Name")`. The output
		iterator passes `printing`, so warnings record whether printing or lowering raised them.
	**/
	public static function beginUnit(kind:String, key:String, printing = false):Void {
		if (currentUnit != null)
			Context.error('internal compiler error: effect ledger unit `$kind:$key` starts while `$currentUnit` is open', Context.currentPos());
		currentUnit = kind + ":" + key;
		EffectLedger.printing = printing;
	}

	public static function endUnit():Void {
		currentUnit = null;
		printing = false;
	}

	/** Adds `count` to effect `kind`/`key` of the current unit and to the total. **/
	public static function add(kind:EffectKind, key:String, count:Int = 1):Void {
		FactReadLog.noteEffect();
		if (count <= 0 || forgotten == (kind : String))
			return;
		var unit = unitEntry(kind, key);
		var byKey = unit.counts.get(kind);
		if (byKey == null) {
			byKey = [];
			unit.counts.set(kind, byKey);
		}
		byKey.set(key, (byKey.exists(key) ? byKey.get(key) : 0) + count);
		var total = totals.get(kind);
		if (total == null) {
			total = [];
			totals.set(kind, total);
		}
		total.set(key, (total.exists(key) ? total.get(key) : 0) + count);
	}

	/** Stores `value` for effect `kind`/`key` of the current unit. **/
	public static function set(kind:EffectKind, key:String, value:String):Void {
		FactReadLog.noteEffect();
		if (forgotten == (kind : String))
			return;
		var unit = unitEntry(kind, key);
		var byKey = unit.values.get(kind);
		if (byKey == null) {
			byKey = [];
			unit.values.set(kind, byKey);
		}
		byKey.set(key, value);
	}

	/**
		Raises a warning that belongs to the current unit's lowering or printing, and records it in the unit
		so a reused unit can raise it again (step 10). Warnings of whole-compilation checks call
		`Context.warning` directly, on a line marked `// effect-ledger: request-level`.

		With `once`, Haxe shows the warning only for the first unit in this compilation that meets the key,
		but every unit that meets it records it (once), so the record does not depend on lowering order.
		Raised outside any unit (a request-level caller of a shared helper), it is not kept for reuse, because
		that code runs again on every request; with the log on, the dump lists it under `request`. Step 10
		must raise a reused unit's warnings through this function so `once` keys still apply.
	**/
	public static function warning(message:String, pos:haxe.macro.Expr.Position, ?once:String):Void {
		FactReadLog.noteEffect();
		if (warningsQuiet)
			return;
		var recorded:Null<Array<UnitWarning>> = if (forgotten == (Warning : String)) null else if (currentUnit != null)
			unitEntry(Warning, message).warnings else if (logging) requestWarnings else null;
		if (recorded != null && (once == null || !Lambda.exists(recorded, earlier -> earlier.once == once))) {
			var info = Context.getPosInfos(pos);
			recorded.push({message: message, file: info.file, min: info.min, max: info.max, once: once, printed: printing});
		}
		if (once != null) {
			if (shownOnce.exists(once))
				return;
			shownOnce.set(once, true);
		}
		Context.warning(message, pos);
	}

	/** A position as `file:min-max`, exactly as Haxe reports it, for `once` keys. **/
	public static function positionKey(pos:haxe.macro.Expr.Position):String {
		var info = Context.getPosInfos(pos);
		return info.file + ":" + info.min + "-" + info.max;
	}

	/** The summed counts of `kind` over all units, by key. Read only. **/
	public static function total(kind:EffectKind):Map<String, Int> {
		var byKey = totals.get(kind);
		return byKey == null ? [] : byKey;
	}

	/** The keys of `kind` recorded by any unit, sorted. **/
	public static function sortedKeys(kind:EffectKind):Array<String> {
		var keys = [for (key in total(kind).keys()) key];
		keys.sort(compareStrings);
		return keys;
	}

	public static function has(kind:EffectKind, key:String):Bool {
		var byKey = totals.get(kind);
		return byKey != null && byKey.exists(key);
	}

	/** The counts of `kind` by unit name, then key. Units without that kind are left out. Read only. **/
	public static function countsByUnit(kind:EffectKind):Map<String, Map<String, Int>> {
		var out:Map<String, Map<String, Int>> = [];
		for (unit => entry in units) {
			var byKey = entry.counts.get(kind);
			if (byKey != null)
				out.set(unit, byKey);
		}
		return out;
	}

	/** The values of `kind` from every unit, by key. A key recorded by two units is an internal compiler error. **/
	public static function valuesOf(kind:EffectKind):Map<String, String> {
		var out:Map<String, String> = [];
		var owner:Map<String, String> = [];
		for (unit => entry in units) {
			var byKey = entry.values.get(kind);
			if (byKey == null)
				continue;
			for (key => value in byKey) {
				if (owner.exists(key))
					Context.error("internal compiler error: effect `" + (kind : String) + "` for `" + key + "` recorded by both `" + owner.get(key)
						+ "` and `" + unit + "`", Context.currentPos());
				owner.set(key, unit);
				out.set(key, value);
			}
		}
		return out;
	}

	/**
		Every unit's effects as sorted `unit<TAB>kind<TAB>key<TAB>count-or-value` lines. A NUL in a key is
		shown as `|`, and a `source-map` value (a file's JSON) as its length and the start of its MD5. A
		warning's key is its file (relative to the working directory, or `.../name` outside it) and Haxe's
		`min-max`; its value is the message, after `once ` when it has a once key.
	**/
	public static function dump():String {
		var lines:Array<String> = [];
		for (unit => entry in units) {
			for (kind => byKey in entry.counts)
				for (key => count in byKey)
					lines.push(unit + "\t" + kind + "\t" + StringTools.replace(key, "\u0000", "|") + "\t" + count);
			for (kind => byKey in entry.values)
				for (key => value in byKey)
					lines.push(unit + "\t" + kind + "\t" + key + "\t"
						+ (kind == (SourceMap : String) ? "<" + value.length + " chars, md5 " + haxe.crypto.Md5.encode(value).substr(0, 12) + ">" : value));
			for (warning in entry.warnings)
				lines.push(warningLine(unit, warning));
		}
		for (warning in requestWarnings)
			lines.push(warningLine("request", warning));
		lines.sort(compareStrings);
		return lines.length == 0 ? "" : lines.join("\n") + "\n";
	}

	/**
		Records a reused unit's saved effects in the current unit (`UnitCache`), as its lowering and printing
		would have. `RustCompiler` calls it at the unit's turn to lower (`printed` false): every count and
		value goes in through `add` and `set`, so the totals include them, and the warnings lowering raised
		are raised again through `warning`, so each is shown (or not, for a `once` key already shown) in the
		same order as when the unit lowers. The output iterator calls it at the unit's turn to print
		(`printed` true) for the warnings printing raised.

		Print-time counts and values go in early, at the turn to lower. Only end-of-compile output reads
		their totals (the metal reports, the optimizer plan, the source map after the last file), so the
		early entry changes nothing.
	**/
	public static function adopt(effects:UnitEffects, printed:Bool):Void {
		if (!printed) {
			for (kind => byKey in effects.counts)
				for (key => count in byKey)
					add(cast kind, key, count);
			for (kind => byKey in effects.values)
				for (key => value in byKey)
					set(cast kind, key, value);
		}
		for (saved in effects.warnings)
			if (saved.printed == printed)
				warning(saved.message, Context.makePosition({file: saved.file, min: saved.min, max: saved.max}), saved.once);
	}

	/** Whether `unit` recorded any effect of `kind`. **/
	public static function unitHas(unit:String, kind:EffectKind):Bool {
		var entry = units.get(unit);
		return entry != null && entry.counts.exists(kind);
	}

	/** A copy of one unit's effects (empty when it recorded none), for `UnitCache`. **/
	public static function unitEffectsCopy(unit:String):UnitEffects {
		var entry = units.get(unit);
		if (entry == null)
			return {counts: [], values: [], warnings: []};
		return {
			counts: [for (kind => byKey in entry.counts) kind => byKey.copy()],
			values: [for (kind => byKey in entry.values) kind => byKey.copy()],
			warnings: [for (warning in entry.warnings) Reflect.copy(warning)]
		};
	}

	static function unitEntry(kind:EffectKind, key:String):UnitEffects {
		var unit = currentUnit;
		if (unit == null) {
			Context.error("internal compiler error: effect `" + (kind : String) + "` for `" + key + "` recorded outside any unit; please report this",
				Context.currentPos());
			return {counts: [], values: [], warnings: []};
		}
		var entry = units.get(unit);
		if (entry == null) {
			entry = {counts: [], values: [], warnings: []};
			units.set(unit, entry);
		}
		return entry;
	}

	static function warningLine(unit:String, warning:UnitWarning):String {
		return unit + "\t" + (Warning : String) + "\t" + displayFile(warning.file) + ":" + warning.min + "-" + warning.max + "\t"
			+ (warning.once == null ? "" : "once ") + warning.message;
	}

	/** A source file for the dump, without the machine's checkout or library paths. **/
	static function displayFile(file:String):String {
		var normalized = file.split("\\").join("/");
		var cwd = Sys.getCwd().split("\\").join("/");
		if (StringTools.startsWith(normalized, cwd))
			return normalized.substr(cwd.length);
		return haxe.io.Path.isAbsolute(normalized) ? ".../" + haxe.io.Path.withoutDirectory(normalized) : normalized;
	}

	static function compareStrings(a:String, b:String):Int {
		return a < b ? -1 : (a > b ? 1 : 0);
	}
}
#end
