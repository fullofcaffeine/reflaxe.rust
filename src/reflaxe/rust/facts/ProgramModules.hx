package reflaxe.rust.facts;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Expr.Position;
import reflaxe.rust.CompilePhaseTimes;
import reflaxe.rust.incremental.StartupCache;

/**
	One file can contain several declarations. Installed std overrides share the compiler class path,
	so only the typed module name can tell them apart there. Haxe's own std is excluded unless the
	request explicitly selects an upstream root.
**/
enum ModuleSourceRoot {
	Application;
	FrameworkStd;
	FrameworkClassPath;
	SelectedUpstreamStd;
	UpstreamStd;
	Toolchain;
}

/** The original Haxe position anchors policy diagnostics, even for secondary types in a module. **/
private typedef ApplicationModule = {
	final type:ModuleType;
	final file:String;
	final path:String;
	final pos:Position;
};

/** The startup cache and Rust type registry have different key formats. Keep each with its declaration. **/
private typedef KeptClass = {
	final type:ClassType;
	final key:String;
	final unitKey:String;
};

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
	- Reflaxe calls filterTypes after dead-code elimination. That call creates a fresh inventory for
	  every request. Never replace the earlier after-typing snapshots with this narrower list.
	- Source ownership is known only at compile start. At that point the compiler records application
	  positions and class identities, then plans emission once before inspecting generated bodies.
	- Consumers treat these arrays as read-only. Only private lists used for sorting are reordered.
	- `test/scripts/module-order-independence.test.js` fails if any other source file calls
	  `Context.getAllModuleTypes()`.
**/
class ProgramModules {
	public final kept:Array<ModuleType>;
	public final sourceRoots:Map<String, ModuleSourceRoot> = [];
	// Keep both positive and negative decisions for this request. The module distinguishes
	// secondary declarations with the same package and name. Reflaxe applies its own filters.
	public final emission:Map<String, Bool> = [];
	public final enums:Array<EnumType> = [];
	// Rust tests need original diagnostic order, before key sorting or duplicate suppression.
	public final testOwners:Array<{final type:ClassType; final isMain:Bool;}> = [];
	public final application:Array<ApplicationModule> = [];
	public final classes:Array<KeptClass> = [];
	public final classesByKey:Map<String, Array<ClassType>> = [];
	public final emittedClasses:Array<ClassType> = [];
	public final rootClasses:Array<ClassType> = [];
	public final rootEnums:Array<EnumType> = [];

	public function new(kept:Array<ModuleType>) {
		this.kept = kept;
	}

	/** Preserve separate declarations with the same runtime key so incremental lookups can reject ambiguity. **/
	public function addClass(cls:ClassType, key:String):Void {
		classes.push({type: cls, key: key, unitKey: StartupCache.classUnitKey(cls)});
		var matches = classesByKey.get(key);
		if (matches == null) {
			classesByKey.set(key, [cls]);
			return;
		}
		for (other in matches)
			if (other.module == cls.module && other.name == cls.name && other.pack.join(".") == cls.pack.join("."))
				return;
		matches.push(cls);
	}

	/**
		Why: Rust's type registry needs the main class, but the crate root declares only other classes.
		What: Freeze both views with the same emission decision, in deterministic key order.
		How: Keep Haxe's declaration order for duplicate selection and send/sync checks. Sort only
		the selected entries. Main status is a property of the declaration, not of its runtime key.
	**/
	public function planClasses(isMain:ClassType->Bool, shouldEmit:(ClassType, Bool)->Bool):Void {
		var emitted:Map<String, Bool> = [];
		var roots:Map<String, Bool> = [];
		var selected = [];
		for (entry in classes) {
			var main = isMain(entry.type);
			if (!shouldEmit(entry.type, main))
				continue;
			if (!entry.type.isExtern)
				testOwners.push({type: entry.type, isMain: main});
			var include = !emitted.exists(entry.key);
			var root = !main && !roots.exists(entry.key);
			if (!include && !root)
				continue;
			emitted.set(entry.key, true);
			if (root)
				roots.set(entry.key, true);
			selected.push({entry: entry, include: include, root: root});
		}
		selected.sort((a, b) -> a.entry.key < b.entry.key ? -1 : (a.entry.key > b.entry.key ? 1 : 0));
		for (item in selected) {
			if (item.include)
				emittedClasses.push(item.entry.type);
			if (item.root)
				rootClasses.push(item.entry.type);
		}
	}

	public static function all():Array<ModuleType> {
		var started = CompilePhaseTimes.start();
		var moduleTypes = Context.getAllModuleTypes();
		CompilePhaseTimes.add("Haxe module list", started);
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
