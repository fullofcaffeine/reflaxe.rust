package reflaxe.rust.analyze;

import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassKind;
import haxe.macro.Type.ClassType;

/**
	Names one source definition that Rust lowering is allowed to emit more than once.

	Why / What / How
	- Haxe stores a default value or constructor body once, but generated Rust may place it at several
	  call, read, or derived-constructor sites. The source byte range identifies the expression, not why
	  those copies belong together.
	- The factories below are the complete admitted set: constructor body, instance method body, method
	  default, constructor default, and read-only static value. Callers cannot invent an arbitrary family
	  string.
	- Both early analysis and Rust construction build this small immutable value from the declaration
	  owner. Its `id` contains only Haxe module/type/field identities and never a machine-local path.
**/
class TypedExprReplayFamily {
	public final id:String;

	/**
		The module of the definition's owner when that owner is a `@:generic` class instance, else null.
		An instance such as `GBox_Int` is its own module but shares its template's source file and positions,
		so lowering names this module where it would otherwise name the file's module (haxe_rust-2jbo).
	**/
	public final genericInstanceModule:Null<String>;

	private function new(id:String, owner:ClassType) {
		if (id == null || id.length == 0 || id.indexOf("\u0000") >= 0)
			throw "Repeated source definitions require a safe stable identity";
		this.id = id;
		this.genericInstanceModule = genericInstanceModuleOf(owner);
	}

	/** `owner`'s module when it is a `@:generic` class instance, else null. */
	public static function genericInstanceModuleOf(owner:Null<ClassType>):Null<String> {
		if (owner == null)
			return null;
		return switch (owner.kind) {
			case KGenericInstance(_, _): owner.module != null && owner.module.length > 0 ? owner.module : null;
			case _: null;
		};
	}

	/** Identifies copies of one class constructor body, including copies inside derived constructors. */
	public static function constructorBody(owner:ClassType):TypedExprReplayFamily {
		requireConstructor(owner, "constructor-body");
		return new TypedExprReplayFamily("constructor-body:" + ownerIdentity(owner), owner);
	}

	/**
		Returns the replay family of an instance method body, or `null` when its decisions stay ordinary.

		Lowering emits an instance method body in its own class, again in each subclass that inherits it,
		and again for `super.method(...)`; every copy replays the decisions saved once for the body
		(haxe_rust-tqub). A `@:generic` method's specializations (`:genericInstance` fields such as
		`wrap_Int`) share one source body but differ in types, so each keeps its own ordinary decisions.
		The representation analysis and lowering both ask this, so they always agree.
	**/
	public static function instanceMethodBodyFor(owner:ClassType, field:ClassField):Null<TypedExprReplayFamily> {
		if (field == null || field.meta.has(":genericInstance"))
			return null;
		return instanceMethodBody(owner, field);
	}

	/**
		Identifies copies of one instance method body: in its own class, as an inherited method of each
		subclass, and as the target of `super.method(...)` (haxe_rust-tqub).
	**/
	public static function instanceMethodBody(owner:ClassType, field:ClassField):TypedExprReplayFamily {
		requireOwner(owner, "instance-method-body");
		if (field == null)
			throw "Instance-method-body replay identities require a method declaration";
		switch (field.kind) {
			case FMethod(_):
			case _:
				throw "Instance-method-body replay identities require a method declaration";
		}
		return new TypedExprReplayFamily("instance-method-body:" + ownerIdentity(owner) + ":" + field.name, owner);
	}

	/** Identifies one method default expression inserted at omitted-argument call sites. */
	public static function methodDefault(owner:ClassType, field:ClassField, index:Int):TypedExprReplayFamily {
		requireOwner(owner, "method-default");
		if (field == null || index < 0)
			throw "Method-default replay identities require a method and non-negative argument index";
		switch (field.kind) {
			case FMethod(_):
			case _:
				throw "Method-default replay identities require a method declaration";
		}
		return new TypedExprReplayFamily("method-default:" + ownerIdentity(owner) + ":" + field.name + ":" + index, owner);
	}

	/** Identifies one constructor default expression inserted at omitted-argument construction sites. */
	public static function constructorDefault(owner:ClassType, index:Int):TypedExprReplayFamily {
		requireConstructor(owner, "constructor-default");
		if (index < 0)
			throw "Constructor-default replay identities require a non-negative argument index";
		return new TypedExprReplayFamily("constructor-default:" + ownerIdentity(owner) + ":" + index, owner);
	}

	/** Identifies one read-only static initializer inserted directly at each generated read site. */
	public static function staticReadOnly(owner:ClassType, field:ClassField):TypedExprReplayFamily {
		requireOwner(owner, "read-only-static");
		if (field == null)
			throw "Read-only-static replay identities require a field declaration";
		var readOnly = field.isFinal;
		switch (field.kind) {
			case FVar(_, AccNever):
				readOnly = true;
			case FVar(_, _):
			case _:
				throw "Read-only-static replay identities require a variable declaration";
		}
		if (!readOnly)
			throw "Read-only-static replay identities require a final or non-writable field";
		return new TypedExprReplayFamily("read-only-static:" + ownerIdentity(owner) + ":" + field.name, owner);
	}

	static function requireConstructor(owner:ClassType, label:String):Void {
		requireOwner(owner, label);
		if (owner.constructor == null || owner.constructor.get() == null)
			throw label + " replay identities require a declared constructor";
	}

	static function requireOwner(owner:ClassType, label:String):Void {
		if (owner == null || owner.name == null || owner.name.length == 0)
			throw label + " replay identities require a declared owner type";
	}

	static function ownerIdentity(owner:ClassType):String {
		var parts = owner.pack == null ? [] : owner.pack.copy();
		parts.push(owner.name);
		var typePath = parts.join(".");
		var modulePath = owner.module == null || owner.module.length == 0 ? typePath : owner.module;
		return modulePath + "#" + typePath;
	}
}
