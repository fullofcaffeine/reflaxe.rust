package reflaxe.rust.analyze;

import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/**
	Decides whether an array value is known to nothing but the expression that gives it.

	Why
	- Haxe treats `Array<Null<Int>>` and `Array<Int>` as the same type, so `return ids.map(id -> map[id])` is
	  valid in a function that returns `Array<Int>`. Rust stores them differently, so such a value needs a new
	  array. A new array is only correct when nobody holds the old one: Haxe programs see a later `push`
	  through every variable that holds the array.

	What
	- Fresh values: array literals, `new Array()`, and the results of `copy`, `map`, `filter`, `concat`,
	  `slice`, `splice` and `split`.
	- The result of a static or `final` method that returns only such values.
	- A local that starts as a fresh value, is never assigned again, is used only through its own methods,
	  indexes and length, and is not read after this expression on any way through the function.

	How
	- Everything else answers `false`, such as a field, a parameter, the result of another function, or a local
	  that a closure mentions. The caller then reports the Haxe line instead of changing what the program does.
**/
class UnsharedArray {
	static final FRESH_RESULTS = ["copy", "map", "filter", "concat", "slice", "splice"];

	/** The methods whose results are being checked, so that a recursive method ends the search. **/
	static var checkedMethods:Array<TypedExpr> = [];

	public static function isUnshared(value:TypedExpr, functionBody:Null<TypedExpr>):Bool {
		return switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null):
				isUnshared(inner, functionBody);
			case TArrayDecl(_):
				true;
			case TNew(classRef, _, _):
				isArrayClass(classRef.get());
			case TCall({expr: TField(_, FInstance(classRef, _, field))}, _):
				var owner = classRef.get();
				isArrayClass(owner) ? FRESH_RESULTS.contains(field.get().name) : owner.pack.length == 0
					&& (owner.name == "String" || owner.name == "EReg") && field.get().name == "split" || field.get().isFinal && returnsUnshared(field.get().expr());
			case TCall({expr: TField(_, FStatic(_, field))}, _):
				field.get().kind.match(FMethod(MethNormal | MethInline)) && returnsUnshared(field.get().expr());
			case TBlock(expressions) if (expressions.length > 0):
				// A local that the block declares is out of reach after the block.
				isUnshared(expressions[expressions.length - 1], value) || isUnshared(expressions[expressions.length - 1], functionBody);
			case TIf(_, whenTrue, whenFalse) if (whenFalse != null):
				isUnshared(whenTrue, functionBody) && isUnshared(whenFalse, functionBody);
			case TLocal(variable):
				functionBody != null && isFinishedLocal(variable, value, functionBody);
			case _:
				false;
		}
	}

	/** Whether every value that a method gives back is known only to its caller. **/
	public static function returnsUnshared(method:Null<TypedExpr>):Bool {
		if (method == null || checkedMethods.contains(method))
			return false;
		var body = switch (method.expr) {
			case TFunction(declaration): declaration.expr;
			case _: method;
		}
		checkedMethods.push(method);
		var results = 0;
		var unshared = true;
		function look(expression:TypedExpr):Void {
			switch (expression.expr) {
				case TFunction(_):
				case TReturn(value) if (value != null):
					results++;
					if (!isUnshared(value, body))
						unshared = false;
					look(value);
				case _:
					TypedExprTools.iter(expression, look);
			}
		}
		look(body);
		checkedMethods.remove(method);
		return results > 0 && unshared;
	}

	static function isArrayClass(type:ClassType):Bool {
		return type.pack.length == 0 && type.module == "Array" && type.name == "Array";
	}

	/**
		Whether `read` is the only use of a fresh local that passes the array on, on every way through the function.

		`return filter == null ? items : items.filter(filter);` reads `items` twice, but only one of the two runs.
	**/
	static function isFinishedLocal(variable:TVar, read:TypedExpr, body:TypedExpr):Bool {
		var startsFresh = false;
		// Another expression can hold the array too, or needs it after `read`.
		var wrong = false;
		// What happened on the way to the current expression.
		var shared = false;
		var isRead = false;
		var left = false;
		// The same without regard for a `return`, for a `catch`, which can run after any part of its `try`.
		var everShared = false;
		var everRead = false;
		var isReached = false;
		// Whether the innermost loop can end, or start its next round, after `read`.
		var brokenRead = false;
		var continuedRead = false;
		// The loops around the current expression since the declaration.
		var loops = 0;

		function isVariable(expression:TypedExpr):Bool {
			return switch (expression.expr) {
				case TLocal(other): other.id == variable.id;
				case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): isVariable(inner);
				case _: false;
			}
		}
		// Whether `expression` passes the array on anywhere other than at `read`. After a `return` no other round
		// follows, except when a `try` around it catches an error.
		function passesOn(expression:TypedExpr, inTry:Bool):Bool {
			return switch (expression.expr) {
				case TReturn(_) if (!inTry): false;
				case TLocal(other) if (other.id == variable.id): expression != read;
				case TField(owner, FInstance(classRef, _, _)) if (isVariable(owner) && isArrayClass(classRef.get())): false;
				case TArray(owner, index) if (isVariable(owner)): passesOn(index, inTry);
				case _:
					var found = false;
					TypedExprTools.iter(expression, inner -> found = found || passesOn(inner, inTry || expression.expr.match(TTry(_, _))));
					found;
			}
		}
		function share():Void {
			shared = everShared = true;
			if (isRead)
				wrong = true;
		}
		function use():Void
			if (isRead)
				wrong = true;
		var scan:TypedExpr->Void = null;
		// Each part starts from here. A part that leaves the function says nothing about what follows.
		function branches(parts:Array<Null<TypedExpr>>):Void {
			var sharedBefore = shared, readBefore = isRead, leftBefore = left;
			var sharedAfter = false, readAfter = false, leftAfter = true;
			for (part in parts) {
				shared = sharedBefore;
				isRead = readBefore;
				left = leftBefore;
				if (part != null)
					scan(part);
				if (left)
					continue;
				leftAfter = false;
				sharedAfter = sharedAfter || shared;
				readAfter = readAfter || isRead;
			}
			shared = sharedAfter;
			isRead = readAfter;
			left = leftAfter;
		}
		scan = expression -> {
			switch (expression.expr) {
				case TVar(declared, initial) if (declared.id == variable.id):
					startsFresh = initial != null && isUnshared(initial, body);
					loops = 0;
					shared = isRead = everShared = everRead = brokenRead = continuedRead = false;
					if (initial != null)
						scan(initial);
				case TLocal(other) if (other.id == variable.id):
					if (expression != read)
						share();
					else {
						if (shared || isRead)
							wrong = true;
						isRead = everRead = isReached = true;
					}
				// `list.push(x)`, `list[i]` and `list.length` do not pass the array on.
				case TField(owner, FInstance(classRef, _, _)) if (isVariable(owner) && isArrayClass(classRef.get())):
					use();
				case TArray(owner, index) if (isVariable(owner)):
					use();
					scan(index);
				case TFunction(_):
					if (mentions(expression, variable))
						share();
				case TIf(condition, whenTrue, whenFalse):
					scan(condition);
					branches([whenTrue, whenFalse]);
				case TSwitch(subject, cases, otherwise):
					scan(subject);
					for (entry in cases)
						for (value in entry.values)
							scan(value);
					branches([for (entry in cases) entry.expr].concat([otherwise]));
				case TTry(value, catches):
					var outerShared = everShared, outerRead = everRead;
					everShared = shared;
					everRead = isRead;
					branches([value]);
					var sharedInside = everShared, readInside = everRead;
					var afterShared = shared, afterRead = isRead, afterLeft = left;
					shared = sharedInside;
					isRead = readInside;
					left = false;
					branches([for (entry in catches) entry.expr]);
					if (!afterLeft) {
						shared = left ? afterShared : shared || afterShared;
						isRead = left ? afterRead : isRead || afterRead;
						left = false;
					}
					everShared = everShared || outerShared;
					everRead = everRead || outerRead;
				case TWhile(_, _, _) | TFor(_, _, _):
					// An earlier round can have run any part of the loop.
					if (passesOn(expression, false))
						share();
					var outside = loops++;
					var sharedBefore = shared, readBefore = isRead;
					var outerBroken = brokenRead, outerContinued = continuedRead;
					brokenRead = continuedRead = false;
					TypedExprTools.iter(expression, scan);
					// The condition runs once more on the way out, and `for` reads its values even when there are none.
					var header = switch (expression.expr) {
						case TWhile(condition, _, _): condition;
						case TFor(_, values, _): values;
						case _: expression;
					};
					if (contains(header, read))
						brokenRead = true;
					if (loops == 0) {
						// The loop declares the local, so nothing after the loop can name it.
						shared = isRead = false;
					} else {
						if (continuedRead && !readBefore || !left && isRead && !readBefore)
							wrong = true;
						// A round that returns says nothing about what follows: the loop ended before it or through a `break`.
						shared = shared || sharedBefore;
						isRead = left ? readBefore || brokenRead : isRead || readBefore || brokenRead;
					}
					brokenRead = outerBroken;
					continuedRead = outerContinued;
					loops = outside;
					left = false;
				case TBreak:
					brokenRead = brokenRead || isRead;
				case TContinue:
					continuedRead = continuedRead || isRead;
				// Only a null in the array can stop this, and then nothing has the new array. A `catch` can use the old one.
				case TReturn(value) if (value != null && isVariable(value)):
					if (isRead || shared && isInside(read, value))
						wrong = true;
					if (isInside(read, value))
						isReached = true;
					left = true;
				case TReturn(_) | TThrow(_):
					TypedExprTools.iter(expression, scan);
					left = true;
				case _:
					TypedExprTools.iter(expression, scan);
			}
		};
		scan(body);
		return startsFresh && !wrong && isReached;
	}

	static function isInside(inner:TypedExpr, outer:TypedExpr):Bool {
		return inner == outer || switch (outer.expr) {
			case TParenthesis(next) | TMeta(_, next) | TCast(next, null): isInside(inner, next);
			case _: false;
		};
	}

	/** Whether `part` is `whole` or an expression anywhere in it. **/
	static function contains(whole:TypedExpr, part:TypedExpr):Bool {
		var found = whole == part;
		if (!found)
			TypedExprTools.iter(whole, inner -> found = found || contains(inner, part));
		return found;
	}

	static function mentions(expression:TypedExpr, variable:TVar):Bool {
		var found = false;
		function look(current:TypedExpr):Void {
			switch (current.expr) {
				case TLocal(other) if (other.id == variable.id):
					found = true;
				case _:
					if (!found)
						TypedExprTools.iter(current, look);
			}
		}
		look(expression);
		return found;
	}
}
