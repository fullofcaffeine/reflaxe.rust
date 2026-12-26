package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.rust.facts.ProgramModules;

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
	- `keptInCompileOrder` is the list Reflaxe lowers: the kept module types in Reflaxe's order, or reversed
	  under the test-only `-D reflaxe_rust_reverse_module_order`.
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
	public static function keptModuleTypes(survivors:Array<ModuleType>):Map<String, Bool> {
		var kept:Map<String, Bool> = [];
		for (moduleType in survivors)
			kept.set(moduleType.getUniqueId(), true);
		return kept;
	}

	/**
		The module types Haxe kept, in the order Reflaxe should lower them: sorted by declaration
		(`getUniqueId`).

		Haxe lists cached modules in a different order from freshly typed ones, so a compile-server request
		lowered and printed in another order than a cold compile, and its warnings came out in another
		order (Fable review of incremental step 10a-4). The sort makes every request use one order.
		`-D reflaxe_rust_reverse_module_order` (test only) reverses the sorted list and says so on stderr,
		so `test/scripts/module-order-independence.test.js` can check that the generated Rust does not
		depend on the order classes are lowered in.
		`ProgramModules.all()` reverses the list every whole-program scan reads under the same define. Incremental
		generation under the compile server relies on that: it will lower only re-typed modules.
	**/
	public static function keptInCompileOrder(moduleTypes:Array<ModuleType>, survivors:Array<ModuleType>):Array<ModuleType> {
		var kept = keptModuleTypes(survivors);
		var keyed:Array<{id:String, moduleType:ModuleType}> = [];
		for (moduleType in moduleTypes) {
			var id = moduleType.getUniqueId();
			if (kept.exists(id))
				keyed.push({id: id, moduleType: moduleType});
		}
		keyed.sort((a, b) -> a.id < b.id ? -1 : (a.id > b.id ? 1 : 0));
		var ordered = [for (entry in keyed) entry.moduleType];
		if (ProgramModules.reversed()) {
			ordered.reverse();
			Sys.stderr().writeString('reflaxe_rust_reverse_module_order: lowering ${ordered.length} module types in reverse order\n');
		}
		return ordered;
	}

	/**
		The declarations that Haxe removed although a kept enum still names them.

		`enum Shape { Points(list:List<Int>); Empty; }` keeps its first case when the program makes no `List`. Haxe
		removes `List`, whose code nobody runs, but the Rust enum needs that type to exist. What Haxe leaves of a
		removed class has no members, so it becomes an empty struct.
	**/
	public static function namedInEnums(survivors:Array<ModuleType>, typed:Array<ModuleType>):Array<ModuleType> {
		var kept = keptModuleTypes(survivors);
		var removed:Map<String, ModuleType> = [for (moduleType in typed) if (!kept.exists(moduleType.getUniqueId())) moduleType.getUniqueId() => moduleType];
		var added:Array<ModuleType> = [];
		var constructors:EnumType->Void = null;
		function visit(type:Type):Void {
			function declaration(moduleType:ModuleType, arguments:Array<Type>):Void {
				for (argument in arguments)
					visit(argument);
				var id = moduleType.getUniqueId();
				if (!removed.exists(id))
					return;
				moduleType = removed.get(id);
				removed.remove(id);
				added.push(moduleType);
				switch (moduleType) {
					case TClassDecl(_.get() => classType):
						if (classType.superClass != null)
							visit(TInst(classType.superClass.t, classType.superClass.params));
						for (parent in classType.interfaces)
							visit(TInst(parent.t, parent.params));
					case TEnumDecl(enumRef):
						constructors(enumRef.get());
					case _:
				}
			}
			switch (TypeTools.follow(type)) {
				case TInst(_.get().kind => KTypeParameter(_), _):
				case TInst(classRef, arguments):
					declaration(TClassDecl(classRef), arguments);
				case TEnum(enumRef, arguments):
					declaration(TEnumDecl(enumRef), arguments);
				case TAbstract(abstractRef, arguments):
					for (argument in arguments)
						visit(argument);
					if (!abstractRef.get().meta.has(":coreType")) {
						var stored = Context.followWithAbstracts(type);
						if (!stored.match(TAbstract(_, _)))
							visit(stored);
					}
				case TFun(arguments, result):
					for (argument in arguments)
						visit(argument.t);
					visit(result);
				case _:
			}
		}
		constructors = enumType ->
			for (constructor in enumType.constructs)
				visit(constructor.type);
		for (moduleType in survivors)
			switch (moduleType) {
				case TEnumDecl(enumRef) if (!enumRef.get().isExtern):
					constructors(enumRef.get());
				case _:
			}
		return added;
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
