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

	What
	- One predicate, `isRustStruct`, used by the representation classifier and by lowering, so both
	  agree on which classes are value structs.

	How
	- The metadata is the opt-in. Declaration and use rules are enforced before lowering by the struct
	  validator; this predicate only answers "did the class opt in".
**/
class RustStructPolicy {
	public static inline final META = ":rustStruct";

	/** Whether `classType` opted into the plain Rust struct representation with `@:rustStruct`. **/
	public static function isRustStruct(classType:Null<ClassType>):Bool {
		return classType != null && classType.meta != null && classType.meta.has(META);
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
				case TInst(classRef, params): isRustStruct(classRef.get()) || Lambda.exists(params, visit);
				case TAbstract(_, params) | TEnum(_, params): Lambda.exists(params, visit);
				case TFun(args, ret): Lambda.exists(args, arg -> visit(arg.t)) || visit(ret);
				case TAnonymous(anonRef): Lambda.exists(anonRef.get().fields, field -> visit(field.type));
				case _: false;
			};
		}
		return visit(type);
	}

	/** Whether `type` (after typedefs and `Null<T>` are followed) is a `@:rustStruct` class value. **/
	public static function isRustStructType(type:Null<Type>):Bool {
		if (type == null)
			return false;
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): isRustStruct(classRef.get());
			case _: false;
		};
	}
}
