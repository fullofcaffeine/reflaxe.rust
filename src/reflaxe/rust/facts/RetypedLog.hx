package reflaxe.rust.facts;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr.Field;

/**
	Records which classes and enums Haxe typed in this compilation, for `-D reflaxe_rust_retyped_log`.

	Why
	- Incremental generation (docs/incremental-generation.md, haxe_rust-qpam) may reuse a class's saved
	  Rust only when Haxe did not type the class again and its read log (`FactReadLog`) still holds. Under
	  a compile server, Haxe types an edited module and the modules that depend on it again, and takes
	  every other module from its cache. This report shows that signal, so a test can check that every
	  generated file that changed after an edit is explained by it or by a changed read-log answer.

	What
	- `install()` runs in the initialization macro of every request. With the define, it adds a global
	  `@:build` hook. Haxe runs build macros only for the types it types in this request, so the hook sees
	  the re-typed classes and enums. A typedef has no build step; the modules that use it are typed again
	  instead.
	- The hook cannot see every type. `@:generic` instances are built without build macros, and types that
	  Haxe loads before the initialization macro runs (`String`, `Array`, `haxe.Exception` and other std
	  types) are typed before the hook exists. `noteLoweredUnit` therefore lists every lowered unit the hook
	  has never seen in this compile server's lifetime as `not tracked`: it must be treated as typed again
	  on every request.
	- `dump()` returns one sorted line per unit, in the read log's unit format (`class:pack.Name`,
	  `enum:pack.Name`; a top-level type prints as `.Name`, like `RustCompiler.classKey`), followed by a tab
	  and `not tracked` for the units above.

	How
	- `retyped` is a plain static, which a compile server initializes again on each request, so it starts
	  empty every time. `seenByHook` is `@:persistent`: it keeps every type the hook has seen since the
	  server started (or since the macro context last changed, which re-types everything), so a cached
	  type is told apart from one the hook can never see.
	- Reflaxe's own server hook (`ReflectCompiler.checkServerCache`) uses the same kind of global build
	  hook; the library's hxml turns that one off.
**/
class RetypedLog {
	public static var enabled(default, null):Bool = false;

	static var retyped:Map<String, Bool> = [];
	static var notTracked:Map<String, Bool> = [];
	@:persistent static var seenByHook:Map<String, Bool> = [];

	public static function install():Void {
		enabled = Context.defined("reflaxe_rust_retyped_log");
		retyped = [];
		notTracked = [];
		// The incremental cache (`UnitCache`) marks every class and enum this hook builds.
		if (enabled || reflaxe.rust.incremental.UnitCache.enabled)
			Compiler.addGlobalMetadata("", "@:build(reflaxe.rust.facts.RetypedLog.onTyped())", true, true, false);
	}

	/**
		The global build hook: notes the type being built. It changes nothing else, except that under the
		incremental cache it marks the type with this typing's token (`UnitCache.markTyped`).
	**/
	public static function onTyped():Null<Array<Field>> {
		var units = switch (Context.getLocalType()) {
			case TInst(ref, _):
				var cls = ref.get();
				reflaxe.rust.incremental.UnitCache.markTyped(cls.meta);
				unitKeys("class", cls.pack, cls.name, cls.meta);
			case TEnum(ref, _):
				var en = ref.get();
				reflaxe.rust.incremental.UnitCache.markTyped(en.meta);
				unitKeys("enum", en.pack, en.name, en.meta);
			case _: [];
		}
		for (unit in units) {
			retyped.set(unit, true);
			seenByHook.set(unit, true);
		}
		return null;
	}

	/**
		The declared key, and the key under `@:native` when the type has one: Haxe applies `@:native` after
		typing, and the compiler names the unit by the path it ends up with (`RustCompiler.declarationKey`).
	**/
	static function unitKeys(kind:String, pack:Array<String>, name:String, meta:haxe.macro.Type.MetaAccess):Array<String> {
		var keys = [kind + ":" + pack.join(".") + "." + name];
		for (entry in meta.extract(":native"))
			if (entry.params != null && entry.params.length > 0)
				switch entry.params[0].expr {
					case EConst(CString(path, _)):
						var dot = path.lastIndexOf(".");
						keys.push(kind + ":" + (dot < 0 ? "." + path : path));
					default:
				}
		return keys;
	}

	/** Called for every lowered class and enum; lists the ones the hook has never seen. **/
	public static function noteLoweredUnit(unit:String):Void {
		if (enabled && !seenByHook.exists(unit))
			notTracked.set(unit, true);
	}

	public static function dump():String {
		var lines = [for (unit in retyped.keys()) unit];
		for (unit in notTracked.keys())
			lines.push(unit + "\tnot tracked");
		lines.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return lines.length == 0 ? "" : lines.join("\n") + "\n";
	}
}
#end
