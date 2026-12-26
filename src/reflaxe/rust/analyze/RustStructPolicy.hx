package reflaxe.rust.analyze;

import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.rust.facts.FactReadLog;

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
	- An inferred class may also hold Strings, enum abstracts, plain enums, and other such classes
	  (haxe_rust-weqr). Those values are immutable and have no identity either, but Rust cannot copy
	  them bit for bit, so such a class is a `Clone` struct instead of a `Copy` struct (`isCloneStruct`):
	  it moves on its last use and is cloned where Haxe reads it again, and its methods borrow `&self`.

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
		Type paths of the inferred classes in `inferredPaths` that hold a value Rust cannot copy bit for bit
		(a String, an enum abstract over String, a Haxe enum, or another such class), so they lower to a
		`Clone` struct, not a `Copy` struct (haxe_rust-weqr). `setInferred` computes it from field types.
		Explicit `@:rustStruct` classes are always `Copy`: their declaration rules allow only Copy fields.
	**/
	static var clonePaths:Map<String, Bool> = [];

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
		return isInferredPath(classKey(classType));
	}

	/**
		Whether inference accepted the class at `path`. Every inferred-set lookup goes through here, so
		the read log (`FactReadLog`, question `struct-kind`) sees each class whose Rust depends on it.
	**/
	static function isInferredPath(path:String):Bool {
		var inferred = anyInferred && inferredPaths.exists(path);
		if (FactReadLog.enabled && !candidateView)
			FactReadLog.record(StructKind, path, structKindAnswer(path));
		return inferred;
	}

	/**
		True while the value-struct body walks run (step 9b-3). They see the candidate set, not the final
		one, so the `struct-kind` and `struct-mutating` taps record nothing then; the walks record
		`struct-inference-input` instead (`inferenceInputAnswer`). A lowered unit must not start while it
		is on.
	**/
	public static var candidateView(default, null):Bool = false;

	static var inferenceInput:Null<String> = null;

	/** Starts the body walks' view; `input` is the `struct-inference-input` answer for this pass. **/
	public static function beginCandidateView(input:String):Void {
		candidateView = true;
		inferenceInput = input;
	}

	public static function endCandidateView():Void {
		candidateView = false;
	}

	/** The `struct-inference-input` answer of the last body walk of this compilation, or null before one. **/
	public static function inferenceInputAnswer():Null<String> {
		return inferenceInput;
	}

	/** The read log's answer for `struct-kind` at `path`: `clone`, `copy`, or `0` when inference did not accept it. **/
	public static function structKindAnswer(path:String):String {
		return anyInferred && inferredPaths.exists(path) ? (clonePaths.exists(path) ? "clone" : "copy") : "0";
	}

	/** Whether `classType` carries `@:rustStruct` (the explicit opt-in, whose rule violations are build errors). **/
	public static function isExplicitRustStruct(classType:Null<ClassType>):Bool {
		return classType != null && classType.meta != null && classType.meta.has(META);
	}

	/** Whether `classType` is a value struct only because inference accepted it in this compilation. **/
	public static function isInferredRustStruct(classType:Null<ClassType>):Bool {
		return classType != null && !isExplicitRustStruct(classType) && isInferredPath(classKey(classType));
	}

	/**
		Installs the classes that `isRustStruct` reports as inferred value structs.

		Why / What / How
		- The rest of the compilation asks `isRustStruct` one class at a time. The inference result is
		  saved here once so that representation analysis, the validator, and lowering give the same
		  answer. `classes` replaces the previous set; an empty array removes it.
	**/
	/** Forgets the body walks' input at the start of a compilation. **/
	public static function resetInferenceInput():Void {
		candidateView = false;
		inferenceInput = null;
	}

	public static function setInferred(classes:Array<ClassType>):Void {
		inferredPaths = [for (classType in classes) classKey(classType) => true];
		anyInferred = classes.length > 0;
		clonePaths = [];
		for (classType in classes)
			if (holdsCloneValue(classType, []))
				clonePaths.set(classKey(classType), true);
	}

	/**
		Whether `classType` is an inferred value struct that lowers to a `Clone` (not `Copy`) struct because a
		field holds a String, an enum abstract over String, a Haxe enum, or another Clone struct.
	**/
	public static function isCloneStruct(classType:Null<ClassType>):Bool {
		if (classType == null)
			return false;
		var path = classKey(classType);
		return isInferredPath(path) && clonePaths.exists(path);
	}

	/** Whether `type` (after typedefs and `Null<T>`) is a value struct that lowers to a `Clone` struct. **/
	public static function isCloneStructType(type:Null<Type>):Bool {
		var classType = structClassOf(type);
		return classType != null && isCloneStruct(classType);
	}

	/** Whether `type` (after typedefs and `Null<T>`) is a value struct that lowers to a `Copy` struct. **/
	public static function isCopyStructType(type:Null<Type>):Bool {
		var classType = structClassOf(type);
		return classType != null && !isCloneStruct(classType);
	}

	/** Whether a stored field of `classType`, or of a struct it holds, has a type that is not Rust `Copy`. **/
	static function holdsCloneValue(classType:ClassType, visiting:Map<String, Bool>):Bool {
		var key = classKey(classType);
		if (visiting.exists(key))
			return false;
		var nextVisiting = visiting.copy();
		nextVisiting.set(key, true);
		for (field in storedFields(classType))
			if (!isCopyFieldType(field.type, nextVisiting))
				return true;
		return false;
	}

	/**
		Whether a value-struct field of this type is Rust `Copy`: Int, Float, Bool, an enum abstract over one of
		them, or a value struct whose fields are all `Copy`. Strings, enum abstracts over String, Haxe enums, and
		Clone structs are not.
	**/
	static function isCopyFieldType(type:Type, visiting:Map<String, Bool>):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, []):
				// The printed path is the package and name joined with `.`, so these are the root-package
				// scalars, recognized without copying the declaration (haxe_rust-sz3l).
				var path = abstractRef.toString();
				if (path == "Int" || path == "Float" || path == "Bool") {
					true;
				} else {
					var abstractType = abstractRef.get();
					isEnumAbstract(abstractType) && isCopyFieldType(abstractType.type, visiting);
				}
			case TInst(classRef, []) if (isRustStructRef(classRef)):
				!holdsCloneValue(classRef.get(), visiting);
			case _: false;
		};
	}

	/** Whether `abstractType` is an `enum abstract` (Haxe marks those with `@:enum`). **/
	public static function isEnumAbstract(abstractType:AbstractType):Bool {
		return abstractType.meta != null && abstractType.meta.has(":enum") && abstractType.params.length == 0;
	}

	/**
		The constructor of `enumType` that a side-effect-free placeholder value uses, or null when there is
		none (haxe_rust-weqr).

		Why / What / How
		- A value struct has a generated `__hx_zeroed()` placeholder, which an owning class stores before
		  its constructor assigns the real value. A Haxe enum has no default value, so the placeholder uses
		  the first constructor, in declaration order, whose arguments can all be zeroed: a scalar, String,
		  or enum abstract argument becomes its default, and an enum argument uses this rule again.
		- An argument whose enum is already being zeroed on the current path is skipped, so the placeholder
		  never needs a `Box`. An enum without such a constructor has no placeholder; value struct
		  inference rejects fields of that enum. Inference also rejects every recursive enum, direct or
		  through another enum (`RustStructValidator.isValueEnum`), before this rule is asked.
	**/
	public static function zeroConstructor(enumType:EnumType, ?path:Map<String, Bool>):Null<EnumField> {
		var key = enumType.pack.concat([enumType.name]).join(".");
		var nextPath = path == null ? new Map<String, Bool>() : path.copy();
		nextPath.set(key, true);
		for (name in enumType.names) {
			var constructor = enumType.constructs.get(name);
			var zeroable = true;
			switch (TypeTools.follow(constructor.type)) {
				case TFun(args, _):
					for (arg in args)
						switch (TypeTools.follow(arg.t)) {
							case TEnum(argEnumRef, _):
								var argEnum = argEnumRef.get();
								if (nextPath.exists(argEnum.pack.concat([argEnum.name]).join(".")) || zeroConstructor(argEnum, nextPath) == null)
									zeroable = false;
							case _:
						}
				case _:
			}
			if (zeroable)
				return constructor;
		}
		return null;
	}

	/**
		Each class's stored fields for this compilation, by module and path.

		Reading `fields` copies every field of the class in Haxe's macro interpreter, and the struct checks
		ask for the same class's stored fields about ten times per compilation (haxe_rust-sz3l). Type
		parameters and constant type arguments are not remembered, because their printed paths can match a
		real class (see `DeclarationPaths`). `clearInferred` empties this at the start of each compilation,
		after dead-code elimination, so no field list from before it is used.
	**/
	static var storedFieldsByClass:Map<String, Array<ClassField>> = [];

	/** The stored (physical) instance fields of a class; computed `(get, never)` properties have no storage. **/
	public static function storedFields(classType:ClassType):Array<ClassField> {
		var remember = switch (classType.kind) {
			case KTypeParameter(_) | KExpr(_): false;
			case _: true;
		};
		var key = classType.module + "|" + classKey(classType);
		if (remember) {
			var known = storedFieldsByClass.get(key);
			if (known != null)
				return known.copy();
		}
		var out:Array<ClassField> = [];
		for (field in classType.fields.get())
			switch (field.kind) {
				case FVar(read, write) if (!isComputedProperty(field, read, write)):
					out.push(field);
				case _:
			}
		if (remember)
			storedFieldsByClass.set(key, out.copy());
		return out;
	}

	/**
		Whether a property has no storage: without `@:isVar`, a property whose read goes through a getter and
		whose write is absent or goes through a setter (Haxe forbids direct field access in those accessors).
	**/
	public static function isComputedProperty(field:ClassField, read:VarAccess, write:VarAccess):Bool {
		return !field.meta.has(":isVar") && read.match(AccCall) && (write.match(AccNever) || write.match(AccNo) || write.match(AccCall));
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

	/**
		Forgets the inferred and explicit struct sets and the remembered stored fields. The compiler calls this
		at the start of each compilation.
	**/
	public static function clearInferred():Void {
		setInferred([]);
		explicitPaths = null;
		storedFieldsByClass = [];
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
		return explicitPaths.exists(path) || isInferredPath(path);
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
	public static function mentionedStructClasses(type:Null<Type>):Array<ClassType>
		return mentionedClasses(type, isRustStructRef);

	/** The classes that `type` mentions and `accepts` takes, without duplicates. **/
	public static function mentionedClasses(type:Null<Type>, accepts:Ref<ClassType>->Bool):Array<ClassType> {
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
					if (accepts(classRef)) {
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
