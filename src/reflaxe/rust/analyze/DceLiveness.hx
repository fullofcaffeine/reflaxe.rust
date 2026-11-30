package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;

using reflaxe.helpers.ModuleTypeHelper;

/**
	Answers "did Haxe's dead-code elimination keep this declaration?" consistently for every consumer.

	Why
	- Haxe prunes a declaration only when it is eligible for dead-code elimination: everything under
	  `-dce full`, or under the default `-dce std` declarations from Haxe's std directories or carrying
	  `@:dce` (the framework's own std receives it in `RustCompiler.markFrameworkStdForDce`).
	- Removed declarations do not vanish from every API. Reflaxe hands the compiler the list captured in
	  `onAfterTyping` (before elimination), so removed classes reached `compileClass` as empty shells and
	  became stub `.rs` files that the crate root never declared. `@:rustExtraSrc` helpers and `@:rustCargo`
	  dependencies on removed classes were still copied as well.

	What
	- `keptModuleTypes` is Haxe's exact result: `Context.getAllModuleTypes()` after elimination no longer
	  lists removed declarations. Emitted files and crate-root `mod` items both follow it.
	- `isLiveOwner` decides whether an owner's Rust helper files and Cargo dependencies are needed. Extern
	  classes stay listed whether or not they are used, so it uses Haxe's own marks instead: an owner is live
	  if elimination does not apply to it, if Haxe marked it `:used`, or if its source carried `@:keep`.

	How
	- `recordTyped` runs in `onAfterTyping`, before elimination, and remembers source `@:keep`, because
	  Haxe later adds `:keep` to classes it removed and never marks kept externs `:used`, so neither mark is
	  reliable afterwards.
	- Nothing here asks Haxe to load a module, so warm compile-server builds gain no dependency edges.
**/
class DceLiveness {
	static var sourceKept:Map<String, Bool> = [];

	/** Clears per-compilation state; called when a new compiler instance starts. **/
	public static function reset():Void {
		sourceKept = [];
	}

	/** Remembers declarations that carried `@:keep` before dead-code elimination ran. **/
	public static function recordTyped(moduleTypes:Array<ModuleType>):Void {
		for (moduleType in moduleTypes) {
			if (moduleType.getCommonData().meta.has(":keep"))
				sourceKept.set(moduleType.getUniqueId(), true);
		}
	}

	/** Unique identities of the module types Haxe kept after dead-code elimination. **/
	public static function keptModuleTypes():Map<String, Bool> {
		var kept:Map<String, Bool> = [];
		for (moduleType in Context.getAllModuleTypes())
			kept.set(moduleType.getUniqueId(), true);
		return kept;
	}

	/** Returns whether `owner`'s Rust helper files and Cargo dependencies belong in the generated crate. **/
	public static function isLiveOwner(owner:ModuleType):Bool {
		var meta = owner.getCommonData().meta;
		if (meta.has(":used") || sourceKept.exists(owner.getUniqueId()))
			return true;
		return switch (Context.definedValue("dce")) {
			case "no": true;
			case "full": false;
			case _: !meta.has(":dce");
		}
	}
}
#end
