package reflaxe.rust.analyze;

import haxe.macro.Type.ClassField;
import haxe.macro.Type.TypedExpr;

/**
	Shares source-expression rules that decide whether one Haxe expression is emitted more than once.

	Why / What / How
	- Haxe stores a default argument on the function declaration, while Rust lowering inserts that
	  expression at every omitted call. Early analysis must save an action only when lowering will
	  actually replay the expression.
	- The rule admits constants and recursively literal-shaped expressions. It rejects locals, `this`,
	  control flow, and other shapes whose meaning depends on the declaration-side scope.
	- Both the early saved-decision collector and call/constructor lowering call this exact helper, so
	  an unsafe default cannot create an unused action and a safe default cannot be emitted unplanned.
**/
class TypedExprEmissionPolicy {
	/**
		Returns the literal initializer that Rust lowering inserts at each read of a read-only static field.

		Why / What / How
		- Reflaxe may omit storage for `static final` literal values, so the Rust builder emits the literal at
		  every read instead.
		- Haxe exposes the same read-only fact in two lifecycle shapes: `isFinal` during early typed
		  analysis and `AccNever` once field access has been normalized for lowering. Accept either shape,
		  then require a constant through metadata, parentheses, or harmless casts. Calls, objects, arrays,
		  and other identity/effect-bearing values remain rejected.
		- Early analysis calls this same helper at static-read sites, so an unused declaration creates no
		  saved action and every emitted read uses the one explicit replay family.
	**/
	public static function staticReadOnlyConstantExpr(field:ClassField):Null<TypedExpr> {
		if (field == null)
			return null;
		var readOnly = field.isFinal;
		switch (field.kind) {
			case FVar(_, AccNever):
				readOnly = true;
			case _:
		}
		if (!readOnly)
			return null;
		var initializer:Null<TypedExpr> = null;
		try
			initializer = field.expr()
		catch (_:haxe.Exception) {}
		if (initializer == null)
			return null;
		return constantThroughWrappers(initializer);
	}

	/**
		Whether a call slot takes the parameter's declared default instead of its own value.

		Why / What / How
		- Haxe applies a parameter default whenever the argument is omitted or `null`. For a skipped optional
		  argument (`f(5)` matching a later parameter), the typer writes a literal `null` into the skipped slot.
		- The compiler emits a default at the caller only when the default is call-site safe. Analysis (which
		  saves the default's representation actions) and lowering both ask this one question, so they agree
		  on every slot. `argument` is `null` for an omitted trailing argument.
		- A `null` that arrives at run time through a variable is not decided here. A number takes the default at
		  the call (`RustCompiler.nullableArgumentOrDefault`), text and an enum inside the function
		  (`textParameterDefaults`).
	**/
	public static function slotTakesDefault(argument:Null<TypedExpr>, defaultExpression:Null<TypedExpr>):Bool {
		if (!defaultArgumentIsCallsiteSafe(defaultExpression))
			return false;
		if (argument == null)
			return true;
		return switch (unwrap(argument).expr) {
			case TConst(TNull): true;
			case _: false;
		}
	}

	public static function defaultArgumentIsCallsiteSafe(expression:TypedExpr):Bool {
		if (expression == null)
			return false;
		var current = unwrap(expression);
		return switch (current.expr) {
			// `shade:Shade = Dark`
			case TConst(_) | TField(_, FEnum(_, _)):
				true;
			case TArrayDecl(values):
				all(values, defaultArgumentIsCallsiteSafe);
			case TObjectDecl(fields):
				if (fields == null) {
					true;
				} else {
					var safe = true;
					for (field in fields)
						if (field == null || !defaultArgumentIsCallsiteSafe(field.expr)) {
							safe = false;
							break;
						}
					safe;
				}
			case TBinop(_, left, right):
				defaultArgumentIsCallsiteSafe(left) && defaultArgumentIsCallsiteSafe(right);
			case TUnop(_, _, value):
				defaultArgumentIsCallsiteSafe(value);
			case TCall(target, arguments):
				defaultArgumentIsCallsiteSafe(target) && all(arguments, defaultArgumentIsCallsiteSafe);
			case TNew(_, _, arguments):
				all(arguments, defaultArgumentIsCallsiteSafe);
			case TCast(inner, _):
				defaultArgumentIsCallsiteSafe(inner);
			case TTypeExpr(_):
				true;
			case _:
				false;
		};
	}

	/** Whether `type` is exactly the class `haxe.<name>`, or a `Null` of it. **/
	public static function isHaxeClass(type:haxe.macro.Type, name:String):Bool {
		return switch (haxe.macro.TypeTools.follow(type)) {
			case TInst(_.get() => {pack: ["haxe"], name: found}, _): found == name;
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): isHaxeClass(inner, name);
			case _: false;
		};
	}

	/**
		Whether `throw value` throws a value typed `haxe.Exception` that a catch may have wrapped.

		Haxe then throws the original value again, so an outer `catch (text:String)` receives the text
		(haxe_rust-whq5). `throw new Exception(...)` throws a fresh object and stays direct.
	**/
	public static function throwsCaughtException(value:TypedExpr):Bool
		return !unwrap(value).expr.match(TNew(_, _, _)) && (isHaxeClass(value.t, "Exception") || isHaxeClass(value.t, "ValueException"));

	static function all(values:Array<TypedExpr>, predicate:TypedExpr->Bool):Bool {
		if (values == null)
			return true;
		for (value in values)
			if (value == null || !predicate(value))
				return false;
		return true;
	}

	static function constantThroughWrappers(expression:TypedExpr):Null<TypedExpr> {
		var current = unwrap(expression);
		return switch (current.expr) {
			case TConst(_): current;
			case TCast(inner, _): constantThroughWrappers(inner);
			case _: null;
		};
	}

	static function unwrap(expression:TypedExpr):TypedExpr {
		var current = expression;
		var changed = true;
		while (changed && current != null) {
			changed = false;
			switch (current.expr) {
				case TMeta(_, inner) | TParenthesis(inner):
					current = inner;
					changed = true;
				case _:
			}
		}
		return current;
	}
}
