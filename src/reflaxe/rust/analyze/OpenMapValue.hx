package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import haxe.macro.TypeTools;

/**
	Gives `Map<K, Dynamic>` its value type back (haxe_rust-n3la).

	Why
	- Haxe replaces `Map<K, V>` with an implementation class such as `StringMap<V>`. It creates an open type
	  variable for `V` and refuses to bind one to `Dynamic`. A constructed map, and every resolved
	  `Map<K, Dynamic>` declaration, then has a value type that names nothing.

	What
	- An open value type of one of the standard map classes is `Dynamic`. Haxe leaves it open only for an
	  untyped value, or for a map whose values nobody uses.
	- The same happens to `value` in `case Some(value)` for an untyped `Option`, and Haxe has no way to write
	  its type. `bindIn` makes it `Dynamic`, as the enum's own type says. // dynamic-usage-guard: allow doc text names Haxe's type
	- Open types anywhere else keep the compiler's "unresolved monomorph" error.

	How
	- Haxe does bind the variable to a typedef of `Dynamic`. All uses of one constructed map share its
	  variable, so `bindIn` needs only the constructor. Resolving a declared type creates a new variable
	  each time, so code that resolves abstracts goes through `follow`.
**/
class OpenMapValue {
	/**
		`Context.followWithAbstracts` with the value type of a map filled in. Call it only after typing:
		while Haxe still types, an open value type may yet become a real one, and binding is final.
	**/
	public static function follow(type:Type):Type {
		var followed = Context.followWithAbstracts(type);
		switch (followed) {
			case TInst(classRef, parameters) if (parameters.length > 0):
				bind(classRef, parameters);
			case _:
		}
		return followed;
	}

	/**
		Fills in the value type of every map that `expression` constructs, and the type of a `null` stored in
		such a map: `map[key] = null` is inlined as `var v = null`, a `Dynamic` variable with an open `null`.
	**/
	public static function bindIn(expression:Null<TypedExpr>):Void {
		if (expression == null)
			return;
		switch (expression.expr) {
			case TNew(classRef, parameters, _) if (parameters.length > 0):
				bind(classRef, parameters);
			case TVar({t: TypeTools.follow(_) => TDynamic(null)}, {expr: TConst(TNull), t: TypeTools.follow(_, true) => TAbstract(_, [open])}):
				bindOpen(open);
			// `var _g = <the value>; var value = _g;`: the second variable has an open type of its own.
			case TVar(local, {expr: TLocal(source), t: TypeTools.follow(_) => TDynamic(null)}) if (isOpen(local.t) && source.name.charAt(0) == "_"):
				bindOpen(local.t);
			case TEnumParameter(subject, constructor, index) if (isOpen(expression.t)):
				switch [TypeTools.follow(subject.t), TypeTools.follow(constructor.type)] {
					case [TEnum(enumRef, arguments), TFun(declared, _)] if (index < declared.length):
						var held = TypeTools.applyTypeParameters(declared[index].t, enumRef.get().params, arguments);
						if (TypeTools.follow(held).match(TDynamic(null)))
							bindOpen(expression.t);
					case _:
				}
			case _:
		}
		TypedExprTools.iter(expression, bindIn);
	}

	static function bind(classRef:Ref<ClassType>, parameters:Array<Type>):Void {
		var value = parameters[parameters.length - 1];
		if (!isOpen(value))
			return;
		if (isMapClass(classRef.get()))
			bindOpen(value);
	}

	/** Whether Haxe implements `Map` with this class. **/
	public static function isMapClass(owner:ClassType):Bool {
		return owner.pack.join(".") == "haxe.ds" && switch (owner.name) {
			case "StringMap" | "IntMap" | "ObjectMap" | "EnumValueMap" | "WeakMap": true;
			case _: false;
		};
	}

	static function bindOpen(type:Type):Void {
		if (isOpen(type))
			Context.unify(type, Context.getType("haxe.BoundaryTypes.MapValue"));
	}

	static function isOpen(type:Type):Bool {
		return type.match(TMono(_.get() => null));
	}
}
#end
