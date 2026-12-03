package reflaxe.rust.analyze;

import haxe.macro.Type;
import haxe.macro.TypeTools;

/**
	RustStructPolicy

	Why
	- Every Haxe class normally lowers to a shared, locked reference (`HxRef<T>`), because Haxe class
	  values have identity and alias-visible mutation. A small immutable value type such as a 2D vector
	  then pays for an `Arc`, a lock, and a heap allocation per value, where Rust would use a plain
	  `Copy` struct.
	- `@:rustStruct` on a `final class` whose fields are all `final` opts into that plain struct. With no
	  mutation and no supertypes, copying a value and sharing it are indistinguishable, except through
	  identity operations (`==`, `null`, Dynamic, reflection). The compiler rejects those for struct
	  values, so the copy representation keeps Haxe semantics in both profiles.
	- In metal a struct may also declare `var` fields (haxe_rust-pfb4). Copies are then observable, so
	  such a struct follows Rust value semantics, which is why portable rejects it; see
	  `RustStructMutation` and `docs/value-structs.md`.
	- An ordinary class without the metadata can get the same lowering when the compiler proves that
	  nothing can tell a copy from a shared reference (haxe_rust-bvhj, "inferred value structs"):
	  `RustStructValidator.infer` checks the same rules, rejects a class instead of failing the build,
	  and saves the accepted classes here for the rest of the compilation.

	What
	- One predicate, `isRustStruct`, used by the representation classifier and by lowering, so both
	  agree on which classes are value structs: a class with `@:rustStruct`, or a class that inference
	  accepted in this compilation.

	How
	- The metadata is the opt-in. Declaration and use rules are enforced before lowering by the struct
	  validator; this predicate only answers "did the class opt in, or was it inferred".
	- The inferred set is per compilation. The compiler clears it at the start of every compilation
	  (`clearInferred`) and installs the accepted classes once (`setInferred`) before representation
	  analysis or lowering asks this predicate. During inference the validator installs the candidate
	  set for a short time, so its rules see candidates as structs while it looks for uses that reject
	  them.
	- `isRustStructRef`, `structClassOf`, `isRustStructType`, and `mentionsStructValue` compare type
	  paths once the program's struct set is known, instead of building each class value.
**/
class RustStructPolicy {
	public static inline final META = ":rustStruct";

	/**
		Type paths (`classKey`) of the classes inferred as value structs in this compilation.
	**/
	static var inferredPaths:Map<String, Bool> = [];

	static var anyInferred = false;

	/**
		Type paths of every `@:rustStruct` class of this compilation, once `setExplicit` has run; null
		before that.

		Why / What / How
		- In the macro interpreter, `classRef.get()` builds a complete `ClassType` value (about 7µs), while
		  `classRef.toString()` returns the type path (about 0.3µs). Struct checks run for most types the
		  compiler looks at, so they compare paths when the complete set is known.
		- The struct validator calls `setExplicit` with every `@:rustStruct` class after scanning the
		  complete typed module list. Until then the checks read the metadata as before. A class has one
		  identity here, its Haxe type path: `ClassType.pack`/`name` and `Ref.toString()` print the same
		  path, and Haxe keeps type paths unique (private types get a module-specific path).
	**/
	static var explicitPaths:Null<Map<String, Bool>> = null;

	/**
		Whether `classType` is a value struct: it opted in with `@:rustStruct`, or inference accepted it
		in this compilation.
	**/
	public static function isRustStruct(classType:Null<ClassType>):Bool {
		if (classType == null)
			return false;
		if (classType.meta != null && classType.meta.has(META))
			return true;
		return anyInferred && inferredPaths.exists(classKey(classType));
	}

	/** Whether `classType` carries `@:rustStruct` (the explicit opt-in, whose rule violations are build errors). **/
	public static function isExplicitRustStruct(classType:Null<ClassType>):Bool {
		return classType != null && classType.meta != null && classType.meta.has(META);
	}

	/** Whether `classType` is a value struct only because inference accepted it in this compilation. **/
	public static function isInferredRustStruct(classType:Null<ClassType>):Bool {
		return classType != null && anyInferred && inferredPaths.exists(classKey(classType)) && !isExplicitRustStruct(classType);
	}

	/**
		Installs the classes that `isRustStruct` reports as inferred value structs.

		Why / What / How
		- The rest of the compilation asks `isRustStruct` one class at a time. The inference result is
		  saved here once so that representation analysis, the validator, and lowering give the same
		  answer. `classes` replaces the previous set; an empty array removes it.
	**/
	public static function setInferred(classes:Array<ClassType>):Void {
		inferredPaths = [for (classType in classes) classKey(classType) => true];
		anyInferred = classes.length > 0;
	}

	/**
		Records every `@:rustStruct` class of the program, so struct checks can compare type paths instead
		of reading each class (see `explicitPaths`).
	**/
	public static function setExplicit(classes:Array<ClassType>):Void {
		for (classType in classes)
			if (!isExplicitRustStruct(classType))
				throw "setExplicit expects `@:rustStruct` classes only: " + classKey(classType);
		explicitPaths = [for (classType in classes) classKey(classType) => true];
	}

	/** Forgets the inferred and explicit struct sets. The compiler calls this at the start of each compilation. **/
	public static function clearInferred():Void {
		setInferred([]);
		explicitPaths = null;
	}

	/**
		`isRustStruct(classRef.get())`, without building the `ClassType` when the program's struct set is
		known (see `explicitPaths`).
	**/
	public static function isRustStructRef(classRef:Ref<ClassType>):Bool {
		if (classRef == null)
			return false;
		if (explicitPaths == null)
			return isRustStruct(classRef.get());
		var path = classRef.toString();
		return explicitPaths.exists(path) || (anyInferred && inferredPaths.exists(path));
	}

	/** The identity of a class within one compilation: its Haxe type path (`pack.Name`), as `Ref.toString()` prints it. **/
	public static function classKey(classType:ClassType):String {
		return classType.pack.length == 0 ? classType.name : classType.pack.join(".") + "." + classType.name;
	}

	/**
		The value-struct class of `type` after typedefs, monomorphs, and `Null<T>`, or null. Same answer as
		following the type and testing the class, but most types need no `Context.follow` round trip.
	**/
	public static function structClassOf(type:Null<Type>):Null<ClassType> {
		if (type == null)
			return null;
		return switch (type) {
			case TInst(classRef, _): isRustStructRef(classRef) ? classRef.get() : null;
			case TAbstract(abstractRef, [inner]) if (abstractRef.toString() == "Null"): structClassOf(inner);
			case TAbstract(_, _) | TEnum(_, _) | TFun(_, _) | TAnonymous(_) | TDynamic(_): null;
			case TMono(ref): structClassOf(ref.get());
			case TLazy(f): structClassOf(f());
			case TType(_, _): structClassOf(TypeTools.follow(type, true));
		};
	}

	/**
		Whether `type` is or contains a `@:rustStruct` value: directly, as `Null<T>`, as a type argument
		(`Array<Vec2>`), in a function type, or in an anonymous-structure field.

		Recursive typedefs (`typedef Tree = {children:Array<Tree>}`) are visited once per typedef, so
		the walk always terminates.
	**/
	public static function mentionsStructValue(type:Null<Type>):Bool {
		var visitedTypedefs:Map<String, Bool> = [];
		function visit(current:Null<Type>):Bool {
			if (current == null)
				return false;
			return switch (current) {
				case TMono(ref): visit(ref.get());
				case TLazy(f): visit(f());
				case TType(typedefRef, params):
					var typedefType = typedefRef.get();
					var key = typedefType.module + ":" + typedefType.name;
					if (visitedTypedefs.exists(key))
						Lambda.exists(params, visit);
					else {
						visitedTypedefs.set(key, true);
						Lambda.exists(params, visit) || visit(TypeTools.follow(current, true));
					}
				case TInst(classRef, params): isRustStructRef(classRef) || Lambda.exists(params, visit);
				case TAbstract(_, params) | TEnum(_, params): Lambda.exists(params, visit);
				case TFun(args, ret): Lambda.exists(args, arg -> visit(arg.t)) || visit(ret);
				case TAnonymous(anonRef): Lambda.exists(anonRef.get().fields, field -> visit(field.type));
				case _: false;
			};
		}
		return visit(type);
	}

	/**
		The value-struct classes (explicit or inferred) that `type` mentions, in the same places
		`mentionsStructValue` looks, without duplicates.
	**/
	public static function mentionedStructClasses(type:Null<Type>):Array<ClassType> {
		var found:Array<ClassType> = [];
		var seen:Map<String, Bool> = [];
		var visitedTypedefs:Map<String, Bool> = [];
		function visit(current:Null<Type>):Void {
			if (current == null)
				return;
			switch (current) {
				case TMono(ref):
					visit(ref.get());
				case TLazy(f):
					visit(f());
				case TType(typedefRef, params):
					for (param in params)
						visit(param);
					var typedefType = typedefRef.get();
					var key = typedefType.module + ":" + typedefType.name;
					if (!visitedTypedefs.exists(key)) {
						visitedTypedefs.set(key, true);
						visit(TypeTools.follow(current, true));
					}
				case TInst(classRef, params):
					if (isRustStructRef(classRef)) {
						var classType = classRef.get();
						if (!seen.exists(classKey(classType))) {
							seen.set(classKey(classType), true);
							found.push(classType);
						}
					}
					for (param in params)
						visit(param);
				case TAbstract(_, params) | TEnum(_, params):
					for (param in params)
						visit(param);
				case TFun(args, ret):
					for (arg in args)
						visit(arg.t);
					visit(ret);
				case TAnonymous(anonRef):
					for (field in anonRef.get().fields)
						visit(field.type);
				case _:
			}
		}
		visit(type);
		return found;
	}

	/** Whether `type` (after typedefs and `Null<T>` are followed) is a `@:rustStruct` class value. **/
	public static function isRustStructType(type:Null<Type>):Bool {
		return structClassOf(type) != null;
	}
}
