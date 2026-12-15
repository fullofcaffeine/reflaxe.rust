package reflaxe.rust;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;

/**
	A declaration's module, package, and name, as read from its `BaseType`.
**/
@:structInit
final class DeclarationName {
	public final module:String;

	/** The package joined with `.`; empty for the root package. **/
	public final packPath:String;

	public final name:String;

	/** Whether the declaration is a type parameter (`KTypeParameter`). Only classes can be. **/
	public final typeParameter:Bool;
}

/**
	Reads a declaration's module, package, and name by its printed path, without copying it.

	Why
	- Reading a declaration (`classRef.get()`) copies the whole declaration in Haxe's macro interpreter,
	  about 10 microseconds each. Type keys and representation fingerprints read a declaration only for
	  its module, package, and name, tens of thousands of times in a large program, over a few dozen
	  distinct declarations (haxe_rust-ozwj, haxe_rust-cddt.1).
	- `Ref.toString()` prints the path cheaply, but a printed path does not always name one declaration:
	  - Before Reflaxe compiles, Haxe replaces a path with its `@:native` name (filters.ml
	    `apply_native_paths`), so the extern `rust.Vec` prints as `Vec`, like a program's own root-package
	    class `Vec`, and several externs can share one native name. Private types print with their module
	    (`pkg._Module.Name`).
	  - A type parameter is a class outside the module types, and its printed path can match a real class:
	    a method's parameter `U` prints as `map.U`, like a class `U` in package `map`.
	  - A constant type argument (`Tag<"tring">`, class kind `KExpr`) is also a class outside the module
	    types. Haxe 4.3 names it after its value (typeload.ml `load_param`): `S` and the string, `I` and
	    the integer, `F` and the float, or `Expr`, all in the root package. `Tag<"tring">` prints `String`.
	  - `import pkg.Mod.Foo as Bar` makes Haxe create a typedef outside the module types
	    (importHandling.ml `rebind`). It prints `pkg._Mod.Bar`, like a private typedef `Bar` declared in
	    `pkg.Mod`, but it belongs to the importing module and names `Foo`.

	What
	- `start` records, after Haxe has applied `@:native` names, which printed paths exactly one typed
	  declaration of each kind prints. `reset` forgets everything.
	- `ofClass`, `ofEnum`, `ofTypedef`, and `ofAbstract` return a declaration's name. They remember it by
	  printed path only when `canRemember` allows it, and otherwise read the declaration as before.

	How
	- `canRemember(kind, path)` requires that exactly one typed declaration of that kind prints the path.
	  For a class it also requires that the path cannot name a type parameter
	  (`pathCannotNameTypeParameter`) and, for a root-package path that a constant type argument could
	  print, that no typed declaration has a type parameter that accepts one. For a typedef it requires
	  that the path cannot name an import alias (`pathMayNameImportAlias`).
	- `start` reads every typed declaration once to find parameters that accept constant arguments.
	  Almost every program looks up `String`, which needs that answer.
	- Everything is per compilation: `start` clears the remembered names, and the compiler calls `reset`
	  when it is constructed and when its output is complete, so no remembered name outlives its compilation.
**/
class DeclarationPaths {
	/** Printed paths tagged by kind (`C`, `E`, `T`, `A`) that exactly one typed declaration prints. **/
	static var uniquePaths:Null<Map<String, Bool>> = null;

	/** Whether any typed declaration has a type parameter that accepts a constant argument. **/
	static var constArguments = false;

	static final classNames:Map<String, DeclarationName> = [];
	static final enumNames:Map<String, DeclarationName> = [];
	static final typedefNames:Map<String, DeclarationName> = [];
	static final abstractNames:Map<String, DeclarationName> = [];

	/** Forgets every path and name; nothing is remembered until the next `start`. **/
	public static function reset():Void {
		uniquePaths = null;
		constArguments = false;
		clearNames();
	}

	/**
		Starts one compilation over every typed declaration (recorded before dead-code elimination, so it
		includes every extern a type can name). Call it after Haxe has applied `@:native` names.
	**/
	public static function start(typedDeclarations:Array<ModuleType>):Void {
		var counts:Map<String, Int> = [];
		for (moduleType in typedDeclarations) {
			var key = switch (moduleType) {
				case TClassDecl(classRef): "C" + classRef.toString();
				case TEnumDecl(enumRef): "E" + enumRef.toString();
				case TTypeDecl(typeRef): "T" + typeRef.toString();
				case TAbstract(abstractRef): "A" + abstractRef.toString();
			};
			var seen = counts.get(key);
			counts.set(key, seen == null ? 1 : seen + 1);
		}
		var unique:Map<String, Bool> = [];
		for (key => count in counts)
			if (count == 1)
				unique.set(key, true);
		uniquePaths = unique;
		constArguments = constArgumentsPossible(typedDeclarations);
		clearNames();
	}

	/**
		Whether a declaration of `kind` (`C`, `E`, `T`, `A`) may be remembered by its printed `path`.
	**/
	public static function canRemember(kind:String, path:String):Bool {
		if (uniquePaths == null || !uniquePaths.exists(kind + path))
			return false;
		if (kind == "T")
			return !pathMayNameImportAlias(path);
		if (kind != "C")
			return true;
		if (!pathCannotNameTypeParameter(path))
			return false;
		return !couldNameConstArgument(path) || !constArguments;
	}

	public static function ofClass(classRef:Ref<ClassType>):Null<DeclarationName> {
		var path = classRef.toString();
		var remembered = classNames.get(path);
		if (remembered != null)
			return remembered;
		var classType = classRef.get();
		if (classType == null)
			return null;
		var name:DeclarationName = {
			module: classType.module,
			packPath: classType.pack == null ? "" : classType.pack.join("."),
			name: classType.name,
			typeParameter: classType.kind.match(KTypeParameter(_))
		};
		if (!name.typeParameter && canRemember("C", path))
			classNames.set(path, name);
		return name;
	}

	public static function ofEnum(enumRef:Ref<EnumType>):Null<DeclarationName> {
		var path = enumRef.toString();
		var remembered = enumNames.get(path);
		if (remembered != null)
			return remembered;
		var enumType = enumRef.get();
		if (enumType == null)
			return null;
		var name = baseName(enumType);
		if (canRemember("E", path))
			enumNames.set(path, name);
		return name;
	}

	public static function ofTypedef(typeRef:Ref<DefType>):Null<DeclarationName> {
		var path = typeRef.toString();
		var remembered = typedefNames.get(path);
		if (remembered != null)
			return remembered;
		var defType = typeRef.get();
		if (defType == null)
			return null;
		var name = baseName(defType);
		if (canRemember("T", path))
			typedefNames.set(path, name);
		return name;
	}

	public static function ofAbstract(abstractRef:Ref<AbstractType>):Null<DeclarationName> {
		var path = abstractRef.toString();
		var remembered = abstractNames.get(path);
		if (remembered != null)
			return remembered;
		var abstractType = abstractRef.get();
		if (abstractType == null)
			return null;
		var name = baseName(abstractType);
		if (canRemember("A", path))
			abstractNames.set(path, name);
		return name;
	}

	/**
		Whether `abstractRef` is the standard `Null<T>` (`StdTypes.Null`), copying the declaration only when its
		printed path is `Null`.

		`StdTypes.Null` has no `@:native` name, so it always prints `Null`, and any other printed path rules it
		out without reading the declaration: copying it costs about 5 microseconds in the macro interpreter,
		printing its path about 40 nanoseconds, and nullability checks ask about every `Int`, `Float` and
		`Bool` they see (haxe_rust-sz3l). A path of `Null` can still name another declaration (an extern with
		`@:native("Null")`), so for that path the declaration's module and name are checked as before.
	**/
	public static function isStdNull(abstractRef:Ref<AbstractType>):Bool {
		if (abstractRef.toString() != "Null")
			return false;
		var abstractType = abstractRef.get();
		return abstractType != null && abstractType.module == "StdTypes" && abstractType.name == "Null";
	}

	static function baseName(type:BaseType):DeclarationName {
		return {
			module: type.module,
			packPath: type.pack == null ? "" : type.pack.join("."),
			name: type.name,
			typeParameter: false
		};
	}

	static function clearNames():Void {
		classNames.clear();
		enumNames.clear();
		typedefNames.clear();
		abstractNames.clear();
	}

	/**
		Whether a printed class path cannot belong to a type parameter.

		Haxe 4.3 names a type parameter after its owner (typeload.ml `type_type_param`):
		- a parameter of a type: the type's package, then the type's name, then the parameter's name
		  (`pkg.sub.G.T`); a parameter's own parameters add the parameter's name the same way;
		- a parameter of a method, constructor, local function, or enum constructor: that one name, then
		  the parameter's name (`map.U`, `new.C`).
		Type and parameter names must start with an uppercase letter (grammar.mly `type_name`). So a
		type parameter's package has exactly one segment, or has a segment that does not start with a
		lowercase letter. A path whose package is empty, or has two or more segments that all start with
		a lowercase letter, names an ordinary class.
	**/
	public static function pathCannotNameTypeParameter(path:String):Bool {
		var lastDot = path.lastIndexOf(".");
		if (lastDot < 0)
			return true;
		var segments = path.substr(0, lastDot).split(".");
		if (segments.length < 2)
			return false;
		for (segment in segments) {
			var first = segment.charCodeAt(0);
			if (first == null || first < "a".code || first > "z".code)
				return false;
		}
		return true;
	}

	/**
		Whether a printed typedef path could belong to an import alias: its last package segment starts
		with `_`. Haxe builds an alias's path from the imported module's private-type form (`pkg._Mod.Bar`,
		or `_Mod.Bar` for a root module), and never counts the alias as a declaration.
	**/
	public static function pathMayNameImportAlias(path:String):Bool {
		var lastDot = path.lastIndexOf(".");
		if (lastDot < 0)
			return false;
		var packageEnd = path.substr(0, lastDot);
		var segmentStart = packageEnd.lastIndexOf(".") + 1;
		return StringTools.fastCodeAt(packageEnd, segmentStart) == "_".code;
	}

	/**
		Whether a constant type argument could print `path`: a root-package name that starts with `S`, `I`,
		or `F`, or is `Expr`. A name with a dot never passes `pathCannotNameTypeParameter`, because its
		first segment starts with an uppercase letter.
	**/
	static function couldNameConstArgument(path:String):Bool {
		if (path.indexOf(".") >= 0)
			return false;
		if (path == "Expr")
			return true;
		var first = path.charCodeAt(0);
		return first == "S".code || first == "I".code || first == "F".code;
	}

	/**
		Whether any typed declaration has a type parameter that accepts a constant argument. Haxe 4.3
		accepts one only for a parameter marked `@:const` or named `Const` or `Rest` (typeload.ml
		`check_const`). Explicit type arguments are written only for types, so declaration parameters are
		the only ones that matter.
	**/
	static function constArgumentsPossible(typedDeclarations:Array<ModuleType>):Bool {
		for (moduleType in typedDeclarations) {
			var params = switch (moduleType) {
				case TClassDecl(classRef):
					var classType = classRef.get();
					classType == null ? null : classType.params;
				case TEnumDecl(enumRef):
					var enumType = enumRef.get();
					enumType == null ? null : enumType.params;
				case TTypeDecl(typeRef):
					var defType = typeRef.get();
					defType == null ? null : defType.params;
				case TAbstract(abstractRef):
					var abstractType = abstractRef.get();
					abstractType == null ? null : abstractType.params;
			};
			if (params != null && acceptsConstArgument(params))
				return true;
		}
		return false;
	}

	static function acceptsConstArgument(params:Array<TypeParameter>):Bool {
		for (param in params) {
			if (param.name == "Const" || param.name == "Rest")
				return true;
			switch (param.t) {
				case TInst(parameterRef, _):
					var parameterClass = parameterRef.get();
					if (parameterClass != null
						&& (parameterClass.meta.has(":const") || acceptsConstArgument(parameterClass.params)))
						return true;
				case _:
			}
		}
		return false;
	}
}
#end
