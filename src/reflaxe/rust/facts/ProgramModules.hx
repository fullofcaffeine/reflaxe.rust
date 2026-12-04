package reflaxe.rust.facts;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;

/**
	The one place the compiler reads Haxe's list of module types.

	Why
	- Incremental generation (haxe_rust-qpam) needs output that does not depend on the order modules
	  are listed in: a warm compile server can list them in another order than a cold compile.
	- The test-only `-D reflaxe_rust_reverse_module_order` checks that. It can only reach a scan that
	  gets its list here, so every scan of `Context.getAllModuleTypes()` does. Lists that Haxe hands to
	  `Context.onAfterTyping` callbacks are not reversed; those callbacks only fill sets and report
	  diagnostics.

	What
	- `all()` returns `Context.getAllModuleTypes()`, reversed when the define is set.
	- `reversed()` says whether the define is set, for `DceLiveness.keptInCompileOrder`, which reverses
	  the list Reflaxe lowers.

	How
	- No cache: some scans run before dead-code elimination and some after, and each must see the list
	  of its own phase. A call costs almost nothing.
	- `test/scripts/module-order-independence.test.js` fails if any other source file calls
	  `Context.getAllModuleTypes()`.
**/
class ProgramModules {
	public static function all():Array<ModuleType> {
		var moduleTypes = Context.getAllModuleTypes();
		if (!reversed())
			return moduleTypes;
		var copy = moduleTypes.copy();
		copy.reverse();
		return copy;
	}

	public static inline function reversed():Bool {
		return Context.defined("reflaxe_rust_reverse_module_order");
	}
}
#end
