package reflaxe.rust.analyze;

import haxe.macro.Type;
import haxe.macro.TypeTools;

/**
	Finds the real method or enum-constructor target behind wrappers that do not create a function value.

	Why
	- Haxe and macros can retain metadata, parentheses, or a same-type cast around a call target.
	- Treating those wrappers differently in representation and no-runtime analysis can invent a stored
	  function value or miss the exact `Sys`, `Type`, or `Reflect` call that requires runtime support.

	What
	- Removes metadata and parentheses.
	- Removes a cast only when both sides are function types with the same complete typed spelling.

	How
	- Callers inspect the returned expression only to classify the immediately invoked target.
	- Type-changing casts, locals, assignments, nested calls, and other expressions remain visible because
	  they may genuinely create or transform a first-class function value.
**/
class TypedCallableTarget {
	public static function transparent(expression:TypedExpr):TypedExpr {
		var current = expression;
		var changed = true;
		while (changed && current != null) {
			changed = false;
			switch (current.expr) {
				case TMeta(_, inner) | TParenthesis(inner):
					current = inner;
					changed = true;
				case TCast(inner, _) if (sameFunctionType(current.t, inner.t)):
					current = inner;
					changed = true;
				case _:
			}
		}
		return current;
	}

	/**
		The object and the name in `object.name(...)` when only the running program knows what `object` is, else null.

		Haxe gives an element of an untyped array the type that its use needs: in `untyped[0].push(4)` the element
		is a record with a `push` function. The element can still be any value, such as an array.
	**/
	public static function untypedMember(callee:TypedExpr):Null<{object:TypedExpr, name:String}> {
		return switch (transparent(callee).expr) {
			case TField(object, FDynamic(name)): {object: object, name: name};
			case TField(object, FAnon(field)) if (isUntypedPart(object)): {object: object, name: field.get().name};
			case _: null;
		}
	}

	/**
		Whether a value comes directly out of untyped data: an element, a field, or the result of a call. Haxe gives
		it the type that its use needs, as in `untyped[0].toUpperCase().charAt(0)`, but does not check it.
	**/
	public static function isUntypedPart(value:TypedExpr):Bool {
		function isUntyped(whole:TypedExpr):Bool
			return TypeTools.follow(whole.t).match(TDynamic(_)) || isUntypedPart(whole);
		return switch (transparent(value).expr) {
			case TArray(whole, _): isUntyped(whole);
			case TField(_, FDynamic(_)): true;
			case TField(whole, FAnon(_)): isUntypedPart(whole);
			case TCall(callee, _): isUntyped(callee);
			case _: false;
		}
	}

	/** The value inside parentheses, metadata and casts. **/
	public static function withoutCasts(value:TypedExpr):TypedExpr {
		return switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): withoutCasts(inner);
			case _: value;
		};
	}

	static function sameFunctionType(outer:Type, inner:Type):Bool {
		if (outer == null || inner == null)
			return false;
		return switch [TypeTools.follow(outer), TypeTools.follow(inner)] {
			case [TFun(outerArguments, outerResult), TFun(innerArguments, innerResult)]:
				if (outerArguments.length != innerArguments.length || typeKey(outerResult) != typeKey(innerResult)) {
					false;
				} else {
					var same = true;
					for (index in 0...outerArguments.length) {
						var outerArgument = outerArguments[index];
						var innerArgument = innerArguments[index];
						if (outerArgument.opt != innerArgument.opt || typeKey(outerArgument.t) != typeKey(innerArgument.t)) {
							same = false;
							break;
						}
					}
					same;
				}
			case _:
				false;
		};
	}

	static inline function typeKey(type:Type):String
		return TypeTools.toString(TypeTools.follow(type));
}
