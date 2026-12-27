package reflaxe.rust.analyze;

import haxe.macro.Type;
import reflaxe.rust.facts.FactReadLog;

/**
	EnumNullPolicy

	Why
	- `var shade:Shade = null` is valid Haxe, but a Rust enum has no null. Giving every enum a null would
	  spoil the Rust of programs that never use one.

	What
	- The enums of this compilation that must hold null: a value of the bare enum type (not `Null<Shade>`)
	  receives the constant `null` somewhere, a field of that type never gets a start value, or the program
	  asks such a value for null (`var c = cells[i]; c == null`, `case null`). An array read beyond the end
	  then gives null, as in Haxe; without such a question it throws at the read.
	- Such an enum gets one more, hidden, last variant (`NULL_VARIANT`). Its Rust type stays `Shade`, and
	  `Null<Shade>` is `Shade` too, because the value carries its own null as `HxString` and `HxRef` do.
	  Every other enum is the plain Rust enum it was.

	How
	- `RepresentationDecisionAnalyzer` saves each place as a seed in its unit's summary. The compiler
	  installs the merged set (`install`) and analyzes again when the set changed, because the null encoding
	  of `Null<Shade>` depends on it.
	- The decision is per enum declaration, so no signature changes and nothing spreads between
	  declarations. `cells[i] == null` is not a seed: lowering asks the array itself.
	- Portable only. In metal the user writes `Null<Shade>`, and lowering reports the Haxe line that does not.
**/
class EnumNullPolicy {
	public static inline final NULL_VARIANT = "__HxNull";

	static var holders:Map<String, Bool> = [];

	/** The enum's type path, which is also what `Ref.toString()` prints. **/
	public static function enumPath(enumType:EnumType):String
		return enumType.pack.concat([enumType.name]).join(".");

	/** Whether the enum at `path` has the null variant in this compilation. **/
	public static function holdsNull(path:String):Bool {
		if (FactReadLog.enabled)
			FactReadLog.record(EnumHoldsNull, path, answer(path));
		return holders.exists(path);
	}

	/** The read log's answer for `enum-holds-null`. **/
	public static function answer(path:String):String
		return holders.exists(path) ? "1" : "0";

	/** Replaces the set; returns whether it changed. **/
	public static function install(paths:Array<String>):Bool {
		var next = [for (path in paths) path => true];
		var changed = false;
		for (path in next.keys())
			changed = changed || !holders.exists(path);
		for (path in holders.keys())
			changed = changed || !next.exists(path);
		holders = next;
		return changed;
	}

	/** Starts a compilation without enums that hold null. **/
	public static function reset():Void
		holders = [];
}
