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
	  indexes and length, and is not read after this expression.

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

	static function isFinishedLocal(variable:TVar, read:TypedExpr, body:TypedExpr):Bool {
		var startsFresh = false;
		var shared = false;
		var repeats = false;
		var lastUse:Null<TypedExpr> = null;
		// The loops around the current expression since the declaration.
		var loops = 0;

		function isVariable(expression:TypedExpr):Bool {
			return switch (expression.expr) {
				case TLocal(other): other.id == variable.id;
				case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): isVariable(inner);
				case _: false;
			}
		}
		function scan(expression:TypedExpr):Void {
			switch (expression.expr) {
				case TVar(declared, initial) if (declared.id == variable.id):
					startsFresh = initial != null && isUnshared(initial, body);
					loops = 0;
					if (initial != null)
						scan(initial);
				case TLocal(other) if (other.id == variable.id):
					lastUse = expression;
					if (expression == read)
						repeats = loops > 0;
					else
						shared = true;
				// `list.push(x)`, `list[i]` and `list.length` do not pass the array on.
				case TField(owner, FInstance(classRef, _, _)) if (isVariable(owner) && isArrayClass(classRef.get())):
					lastUse = expression;
				case TArray(owner, index) if (isVariable(owner)):
					lastUse = expression;
					scan(index);
				case TFunction(_):
					if (mentions(expression, variable))
						shared = true;
				case TWhile(_, _, _) | TFor(_, _, _):
					var outside = loops++;
					TypedExprTools.iter(expression, scan);
					loops = outside;
				case _:
					TypedExprTools.iter(expression, scan);
			}
		}
		scan(body);
		return startsFresh && !shared && !repeats && lastUse == read;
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
