package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/**
	Which fields a constructor can give their value when the object is made.

	Why
	- Rust makes an object with a value for every field. A field set later needs a placeholder first, and the
	  assignment takes a lock. Some types have no placeholder at all, such as a bare `T` (haxe_rust-ubw7).

	What
	- `canBeFirstValue` says whether `this.field = value` at the start of a constructor can be such a first value.
	- `givesFirstValue` says whether a constructor or the parents that it calls do that for a field.

	How
	- Only leading assignments count. `super(...)` runs the leading assignments of the parent at its place. Everything
	  after the first other statement runs when the object exists. The constructor lowering uses the same rules, so the
	  analysis cannot expect a value that the lowering does not give.
**/
class ConstructorStart {
	/** Whether `value`, assigned to `field` first, does not need the object. An unknown `field` has no declared type. **/
	public static function canBeFirstValue(field:Null<ClassField>, value:TypedExpr):Bool {
		if (usesOnlyArgumentsAndConstants(value))
			return true;
		// A field of type `T` has no placeholder, so any value that does not need the object comes first.
		return field != null && GenericNeedAnalyzer.openParameter(field.type) != null && !mentionsThis(value)
			&& !TypedExprControlFlow.returnsFromItself(value);
	}

	/** Whether making an object with the constructor of `classType` starts `field` with a value other than `null`. **/
	public static function givesFirstValue(classType:ClassType, field:String):Bool {
		var given:Map<String, Bool> = [];
		// True or false once that is certain; null when only leading assignments ran and none was for `field`.
		function follow(owner:Null<ClassType>):Null<Bool> {
			var body = owner == null || owner.constructor == null ? null : switch (owner.constructor.get().expr()) {
				case {expr: TFunction(fn)}: fn.expr;
				case _: null;
			};
			var statements = body == null ? null : switch (unwrap(body).expr) {
				case TBlock(all): all;
				case _: null;
			};
			if (statements == null)
				return false;
			for (statement in statements)
				switch (unwrap(statement).expr) {
					case TConst(TNull):
					case TCall(target, arguments) if (unwrap(target).expr.match(TConst(TSuper)) && !Lambda.exists(arguments, mentionsThis)):
						var answer = follow(owner.superClass == null ? null : owner.superClass.t.get());
						if (answer != null)
							return answer;
					case TBinop(OpAssign, target, value):
						switch (unwrap(target).expr) {
							case TField(receiver, FInstance(_, _, _.get() => assigned))
								if (unwrap(receiver).expr.match(TConst(TThis)) && !given.exists(assigned.name) && startsWith(assigned, value)):
								if (assigned.name == field)
									return !unwrap(value).expr.match(TConst(TNull));
								given.set(assigned.name, true);
							case _:
								return false;
						}
					case _:
						return false;
				}
			return null;
		}
		return follow(classType) == true;
	}

	static function startsWith(field:ClassField, value:TypedExpr):Bool {
		// A private array can be stored without its handle, and then only a new array is a first value.
		var isArray = switch (haxe.macro.TypeTools.follow(field.type)) {
			case TInst(_.get() => type, _): type.pack.length == 0 && type.name == "Array";
			case _: false;
		};
		return isArray ? PrivateArrayFieldAnalyzer.isNewArray(value) && canBeFirstValue(field, value) : canBeFirstValue(field, value);
	}

	static function usesOnlyArgumentsAndConstants(value:TypedExpr):Bool {
		return switch (value.expr) {
			case TConst(constant): !constant.match(TThis | TSuper);
			case TLocal(_) | TTypeExpr(_): true;
			case TNew(_, _, parts) | TArrayDecl(parts): Lambda.foreach(parts, usesOnlyArgumentsAndConstants);
			case TObjectDecl(fields): Lambda.foreach(fields, field -> usesOnlyArgumentsAndConstants(field.expr));
			case TBinop(_, left, right) | TArray(left, right): usesOnlyArgumentsAndConstants(left) && usesOnlyArgumentsAndConstants(right);
			case TCall(callee, arguments): usesOnlyArgumentsAndConstants(callee) && Lambda.foreach(arguments, usesOnlyArgumentsAndConstants);
			case TUnop(_, _, inner) | TField(inner, _) | TCast(inner, _) | TParenthesis(inner) | TMeta(_, inner): usesOnlyArgumentsAndConstants(inner);
			case _: false;
		};
	}

	static function mentionsThis(expression:TypedExpr):Bool {
		var found = expression.expr.match(TConst(TThis | TSuper));
		if (!found)
			TypedExprTools.iter(expression, part -> found = found || mentionsThis(part));
		return found;
	}

	static function unwrap(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TParenthesis(inner) | TMeta(_, inner): unwrap(inner);
			case _: expression;
		};
	}
}
#end
