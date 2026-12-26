package reflaxe.rust.analyze;

import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.helpers.TypeHelper;

private typedef TypedSwitchCase = {
	var values:Array<TypedExpr>;
	var expr:TypedExpr;
}

/** The ways control can leave a body before its end, apart from exceptions. **/
typedef BodyExits = {
	var returns:Bool;
	var breaks:Bool;
	var continues:Bool;
}

/**
	Shares the conservative typed-Haxe control-flow facts used before and during Rust construction.

	Why / What / How
	- Early analysis used to keep scanning after an exhaustive switch while Rust lowering stopped, which
	  created saved `Dynamic` actions that could never be used. Nullable mutable-reference lowering had
	  the inverse problem: it treated the same exhaustive switch as incomplete and moved its `Option`.
	- This helper recognizes only control flow Haxe's typed tree proves: direct exits, complete `if`
	  expressions, and complete Bool or enum switches.
	- Uncertain patterns, nullable subjects, guards, and incomplete switches return `false`. Callers may
	  miss an optimization, but they must never discard reachable source or move a value on a guess.
**/
class TypedExprControlFlow {
	/**
		The reads of locals that end a function body: a returned local, or one that the last expression gives.

		Nothing in the function reads such a local afterwards, so its value can move out (haxe_rust-yyvm). A read
		inside a `try` body is left out: that body is a Rust closure, and a `catch` can still read the local.
		Nested functions are separate bodies.
	**/
	public static function finalLocalReads(body:TypedExpr):haxe.ds.ObjectMap<{}, Bool> {
		var reads:haxe.ds.ObjectMap<{}, Bool> = new haxe.ds.ObjectMap();
		function give(expression:TypedExpr):Void {
			switch (expression.expr) {
				case TLocal(_):
					reads.set(expression, true);
				case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
					give(inner);
				case TBlock(expressions) if (expressions.length > 0):
					give(expressions[expressions.length - 1]);
				case TIf(_, thenExpression, elseExpression) if (elseExpression != null):
					give(thenExpression);
					give(elseExpression);
				case TSwitch(_, cases, defaultExpression):
					for (entry in cases)
						give(entry.expr);
					if (defaultExpression != null)
						give(defaultExpression);
				case TTry(_, catches):
					for (entry in catches)
						give(entry.expr);
				case _:
			}
		}
		function findReturns(expression:TypedExpr):Void {
			switch (expression.expr) {
				case TFunction(_):
				case TTry(_, catches):
					for (entry in catches)
						findReturns(entry.expr);
				case TReturn(value) if (value != null):
					give(value);
					findReturns(value);
				case _:
					TypedExprTools.iter(expression, findReturns);
			}
		}
		give(body);
		findReturns(body);
		return reads;
	}

	public static function stopsFollowingStatements(expression:TypedExpr):Bool {
		if (expression == null)
			return false;
		var current = unwrap(expression);
		return switch (current.expr) {
			case TReturn(_) | TThrow(_) | TBreak | TContinue:
				true;
			case TCast(inner, _):
				stopsFollowingStatements(inner);
			case TBlock(expressions):
				var stops = false;
				for (child in expressions) {
					if (stopsFollowingStatements(child)) {
						stops = true;
						break;
					}
				}
				stops;
			case TIf(_, thenExpression, elseExpression) if (elseExpression != null):
				stopsFollowingStatements(thenExpression) && stopsFollowingStatements(elseExpression);
			case TSwitch(subject, cases, defaultExpression):
				var complete = switchIsExhaustive(subject, cases, defaultExpression);
				if (complete) {
					for (entry in cases)
						if (!stopsFollowingStatements(entry.expr)) {
							complete = false;
							break;
						}
					if (complete && defaultExpression != null)
						complete = stopsFollowingStatements(defaultExpression);
				}
				complete;
			case _:
				false;
		};
	}

	/**
		Whether a constructor gives `this.field` its value before anything else can use the object, so that the
		object can be made with that value (haxe_rust-7okb).

		That is an assignment of a value other than `null` among the first statements. Code that does not use `this`,
		assignments of other fields and a `super(...)` call can come before it.
	**/
	public static function firstAssignsThisField(body:TypedExpr, field:String):Bool {
		function mentionsThis(expression:TypedExpr):Bool {
			var found = false;
			function visit(part:TypedExpr):Void {
				found = found || part.expr.match(TConst(TThis | TSuper));
				if (!found)
					TypedExprTools.iter(part, visit);
			}
			visit(expression);
			return found;
		}
		var statements = switch (unwrap(body).expr) {
			case TBlock(all): all;
			case _: [body];
		};
		for (statement in statements)
			switch (unwrap(statement).expr) {
				case TBinop(OpAssign, target, value) if (!mentionsThis(value)):
					switch (unwrap(target).expr) {
						case TField(receiver, FInstance(_, _, fieldRef)) if (unwrap(receiver).expr.match(TConst(TThis))):
							if (fieldRef.get().name == field)
								return !unwrap(value).expr.match(TConst(TNull));
						case _:
							if (mentionsThis(statement))
								return false;
					}
				case TCall({expr: TConst(TSuper)}, _):
				case _:
					if (mentionsThis(statement) || returnsFromItself(statement))
						return false;
			}
		return false;
	}

	/**
		Whether `body` assigns `this.field` on every path that can end normally.

		Rust needs a value for every field before the constructor body runs. For a type with no null, the
		value used until then is visible to the program unless this answers true. A `return` before the
		assignment, a loop body, a function literal and the right side of `&&`, `||` or `??` prove nothing.
	**/
	public static function alwaysAssignsThisField(body:TypedExpr, field:String):Bool {
		var returnsEarly = false;
		function assignsField(target:TypedExpr):Bool {
			return switch (unwrap(target).expr) {
				case TField(receiver, FInstance(_, _, fieldRef)): unwrap(receiver).expr.match(TConst(TThis)) && fieldRef.get().name == field;
				case _: false;
			};
		}
		// Answers whether the field is assigned after `expression`, given whether it was before.
		function walk(expression:Null<TypedExpr>, assigned:Bool):Bool {
			if (expression == null)
				return assigned;
			var current = unwrap(expression);
			switch (current.expr) {
				case TBinop(OpAssign, target, value):
					var after = walk(value, walk(target, assigned));
					return after || assignsField(target);
				case TBinop(OpBoolAnd | OpBoolOr | OpNullCoal, left, right):
					var after = walk(left, assigned);
					walk(right, after);
					return after;
				case TIf(condition, thenExpression, elseExpression):
					var before = walk(condition, assigned);
					var afterThen = walk(thenExpression, before);
					return walk(elseExpression, before) && afterThen;
				case TSwitch(subject, cases, defaultExpression):
					var before = walk(subject, assigned);
					var every = true;
					for (entry in cases)
						every = walk(entry.expr, before) && every;
					if (defaultExpression != null)
						every = walk(defaultExpression, before) && every;
					return before || every && switchIsExhaustive(subject, cases, defaultExpression);
				case TWhile(condition, loopBody, _):
					var after = walk(condition, assigned);
					walk(loopBody, after);
					return after;
				case TFor(_, iterated, loopBody):
					var after = walk(iterated, assigned);
					walk(loopBody, after);
					return after;
				case TTry(tryBody, catches):
					var every = walk(tryBody, assigned);
					for (handler in catches)
						every = walk(handler.expr, assigned) && every;
					return every;
				case TFunction(_):
					return assigned;
				case TReturn(value):
					if (!walk(value, assigned))
						returnsEarly = true;
					return true;
				case TThrow(value):
					walk(value, assigned);
					return true;
				case _:
					var after = assigned;
					TypedExprTools.iter(current, child -> after = walk(child, after));
					return after;
			}
		}
		var root = switch (body.expr) {
			case TFunction(fn): fn.expr;
			case _: body;
		};
		var assigned = walk(root, false);
		return assigned && !returnsEarly;
	}

	/** Whether `body` has a `return` of its own, outside nested functions. **/
	public static function returnsFromItself(body:TypedExpr):Bool {
		return switch (body.expr) {
			case TReturn(_): true;
			case TFunction(_): false;
			case _:
				var found = false;
				TypedExprTools.iter(body, child -> found = found || returnsFromItself(child));
				found;
		};
	}

	/**
		Whether control never passes the end of `body`: like `stopsFollowingStatements`, and also for an
		endless loop and for a `try` whose body and every handler leave.
	**/
	public static function neverReachesEnd(body:Null<TypedExpr>):Bool {
		if (body == null)
			return false;
		if (stopsFollowingStatements(body))
			return true;
		var current = unwrap(body);
		return switch (current.expr) {
			case TBlock(statements): Lambda.exists(statements, neverReachesEnd);
			case TIf(_, thenExpression, elseExpression): neverReachesEnd(thenExpression) && neverReachesEnd(elseExpression);
			case TSwitch(subject, cases, defaultExpression):
				switchIsExhaustive(subject, cases, defaultExpression)
				&& !Lambda.exists(cases, entry -> !neverReachesEnd(entry.expr))
				&& (defaultExpression == null || neverReachesEnd(defaultExpression));
			case TTry(tryBody, catches): neverReachesEnd(tryBody) && !Lambda.exists(catches, handler -> !neverReachesEnd(handler.expr));
			case TWhile(condition, loopBody, true): unwrap(condition).expr.match(TConst(TBool(true))) && !exitsOf(loopBody).breaks;
			case _: false;
		};
	}

	/**
		Whether the body of a function with a result can reach its end without one.

		Haxe accepts a function whose last statement is a switch that returns for every declared value of an
		enum abstract, and drops the statements after such a switch. A value that the enum abstract does not
		declare, as `enum abstract Level(Int) from Int` can hold, still passes it.
	**/
	public static function canEndWithoutResult(body:Null<TypedExpr>):Bool {
		if (body == null)
			return false;
		var current = unwrap(body);
		return switch (current.expr) {
			case TBlock(statements) if (statements.length > 0):
				var stopping = Lambda.find(statements, stopsFollowingStatements);
				canEndWithoutResult(stopping == null ? statements[statements.length - 1] : stopping);
			case TIf(_, thenExpression, elseExpression) if (elseExpression != null):
				canEndWithoutResult(thenExpression) || canEndWithoutResult(elseExpression);
			case TSwitch(subject, cases, defaultExpression):
				defaultExpression == null && (enumAbstractValues(subject.t) != null || !switchIsExhaustive(subject, cases, null))
				|| canEndWithoutResult(defaultExpression)
				|| Lambda.exists(cases, entry -> canEndWithoutResult(entry.expr));
			case TTry(tryBody, catches): canEndWithoutResult(tryBody) || Lambda.exists(catches, handler -> canEndWithoutResult(handler.expr));
			case _: false;
		};
	}

	/** How `body` can leave itself: by `return`, or by `break`/`continue` of a loop around it. Nested functions do not count. **/
	public static function exitsOf(body:TypedExpr):BodyExits {
		var exits:BodyExits = {returns: false, breaks: false, continues: false};
		function walk(expression:TypedExpr, inLoop:Bool):Void {
			switch (expression.expr) {
				case TReturn(value):
					exits.returns = true;
					if (value != null)
						walk(value, inLoop);
				case TBreak:
					if (!inLoop)
						exits.breaks = true;
				case TContinue:
					if (!inLoop)
						exits.continues = true;
				case TWhile(_, _, _) | TFor(_, _, _):
					TypedExprTools.iter(expression, child -> walk(child, true));
				case TFunction(_):
				case _:
					TypedExprTools.iter(expression, child -> walk(child, inLoop));
			}
		}
		walk(body, false);
		return exits;
	}

	/** Whether Haxe marked the subject of a switch that names every value. Such a switch throws for null here. **/
	static function markedExhaustive(subject:TypedExpr):Bool {
		return switch (subject.expr) {
			case TMeta({name: ":exhaustive"}, _): true;
			case TMeta(_, inner) | TParenthesis(inner): markedExhaustive(inner);
			case _: false;
		};
	}

	/** Returns true only when every possible typed Bool/enum value has an unguarded case. */
	public static function switchIsExhaustive(subject:TypedExpr, cases:Array<TypedSwitchCase>, defaultExpression:Null<TypedExpr>):Bool {
		if (defaultExpression != null)
			return true;
		if (subject == null || cases == null || cases.length == 0 || isNullable(subject.t) && !markedExhaustive(subject))
			return false;
		for (entry in cases)
			if (entry == null)
				return false;

		var current = unwrap(subject);
		switch (current.expr) {
			case TEnumIndex(enumExpression):
				var enumType = enumFromType(enumExpression.t);
				if (enumType == null || isNullable(enumExpression.t))
					return false;
				var seen:Map<Int, Bool> = [];
				for (entry in cases)
					for (value in entry.values)
						switch (unwrap(value).expr) {
							case TConst(TInt(index)): seen.set(index, true);
							case _: return false;
						}
				for (field in enumType.constructs)
					if (!seen.exists(field.index))
						return false;
				return true;
			case _:
		}

		if (TypeHelper.isBool(TypeTools.follow(subject.t))) {
			var sawTrue = false;
			var sawFalse = false;
			for (entry in cases)
				for (value in entry.values)
					switch (unwrap(value).expr) {
						case TConst(TBool(true)): sawTrue = true;
						case TConst(TBool(false)): sawFalse = true;
						case _: return false;
					}
			return sawTrue && sawFalse;
		}

		var declaredValues = enumAbstractValues(subject.t);
		if (declaredValues != null) {
			var seenValues = [for (entry in cases) for (value in entry.values) constantKey(value)];
			return !seenValues.contains(null) && Lambda.foreach(declaredValues, value -> value != null && seenValues.contains(value));
		}

		var enumType = enumFromType(subject.t);
		if (enumType == null)
			return false;
		var seenNames:Map<String, Bool> = [];
		for (entry in cases)
			for (value in entry.values) {
				var name = enumConstructorName(value);
				if (name == null)
					return false;
				seenNames.set(name, true);
			}
		for (name in enumType.constructs.keys())
			if (!seenNames.exists(name))
				return false;
		return true;
	}

	/** The constants of an enum abstract as `constantKey` writes them, or null for any other type. **/
	static function enumAbstractValues(type:Type):Null<Array<Null<String>>> {
		return switch (type) {
			case TAbstract(abstractRef, _) if (abstractRef.get().meta.has(":enum") && abstractRef.get().impl != null):
				[
					for (field in abstractRef.get().impl.get().statics.get())
						if (field.meta.has(":enum") && field.meta.has(":impl")) constantKey(field.expr())
				];
			case TAbstract(nullRef, [inner]) if (nullRef.get().name == "Null" && nullRef.get().pack.length == 0): enumAbstractValues(inner);
			case TType(_, _) | TLazy(_): enumAbstractValues(TypeTools.follow(type, true));
			case TMono(ref): ref.get() == null ? null : enumAbstractValues(ref.get());
			case _: null;
		}
	}

	/** A constant with its kind, so that `1` and `"1"` differ; null for any other expression. **/
	static function constantKey(expression:Null<TypedExpr>):Null<String> {
		if (expression == null)
			return null;
		return switch (expression.expr) {
			case TConst(TInt(value)): "i" + value;
			case TConst(TFloat(value)): "f" + value;
			case TConst(TString(value)): "s" + value;
			case TConst(TBool(value)): "b" + value;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): constantKey(inner);
			case _: null;
		}
	}

	static function enumConstructorName(expression:TypedExpr):Null<String> {
		var current = unwrap(expression);
		return switch (current.expr) {
			case TCast(inner, _): enumConstructorName(inner);
			case TField(_, FEnum(_, field)): field.name;
			case TCall(target, _): switch (unwrap(target).expr) {
					case TField(_, FEnum(_, field)): field.name;
					case _: null;
				}
			case _: null;
		};
	}

	static function enumFromType(type:Type):Null<EnumType> {
		if (type == null)
			return null;
		return switch (TypeTools.follow(type)) {
			case TEnum(enumRef, _): enumRef.get();
			case _: null;
		};
	}

	static function isNullable(type:Type):Bool {
		if (type == null)
			return false;
		var spelling = TypeTools.toString(type);
		return spelling == "Null" || StringTools.startsWith(spelling, "Null<");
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
