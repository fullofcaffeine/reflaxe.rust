#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.compiler.TypeUsageTracker;

using reflaxe.helpers.ModuleTypeHelper;

/**
	Pins what Reflaxe's type-usage tracker reports for one class.

	Why
	- The Rust compiler turns this report into `usedModulePaths`, which selects runtime features. The
	  tracker removes duplicate references with an internal key; a cheaper key must report exactly
	  the same declarations at the same usage levels.

	What
	- Tracks `typeusage.Subject`, which refers to a superclass, an interface, an enum, a typedef through
	  an import alias, an abstract, private types of its own module, and a function type.
	- Prints one sorted row per reported entry: `<level>|module|<module path>` for a declaration and
	  `<level>|type|<type>` for a function or anonymous type.

	How
	- Runs after typing, so the tracker sees the same typed declarations as the compiler. Like the
	  vendored Reflaxe, it never calls `TypeUsageTracker.init`, so function types do not add `haxe.Function`.
	- `test/scripts/type-usage-tracker.test.js` compares the rows.
**/
class TypeUsageTrackerContract {
	public static function run():Void {
		Context.onAfterTyping(moduleTypes -> {
			var subject:Null<ModuleType> = null;
			for (moduleType in moduleTypes) {
				switch (moduleType) {
					case TClassDecl(c) if (c.toString() == "typeusage.Subject"):
						subject = moduleType;
					case _:
				}
			}
			if (subject == null)
				Context.fatalError("typeusage.Subject was not typed", Context.currentPos());
			var rows:Array<String> = [];
			var usage = TypeUsageTracker.trackTypesInModuleType(subject);
			for (level in usage.keys()) {
				for (entry in usage.get(level)) {
					rows.push(level + "|" + switch (entry) {
						case EModuleType(moduleType): "module|" + moduleType.getPath();
						case EType(type): "type|" + TypeTools.toString(type);
					});
				}
			}
			rows.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
			Sys.println(rows.join("\n"));
		});
	}
}
#end
