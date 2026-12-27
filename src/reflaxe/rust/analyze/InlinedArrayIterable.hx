package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import haxe.macro.TypeTools;

/**
	Gives the local that Haxe creates for the `Iterable` argument of an inlined function the array's own type
	(haxe_rust-mwai).

	Why
	- Haxe inlines `Lambda.count(shelf.books)` as `{ var it:Iterable<String> = shelf.books; for (x in it) ... }`.
	  Lowered as written, `it` is a record that holds a closure, made only to loop over the array once.

	What
	- Within one statement list, such a local is declared as the array, and `it.iterator()` is the array's own.
	- A local that the code uses in any other way is left alone. Without such a local the same list is returned.
**/
class InlinedArrayIterable {
	public static function withArrayTypes(statements:Array<TypedExpr>):Array<TypedExpr> {
		var out:Null<Array<TypedExpr>> = null;
		for (index in 0...statements.length) {
			var current = out == null ? statements : out;
			switch (current[index].expr) {
				case TVar(local, init) if (init != null && isIterable(local.t)):
					var array = arrayValue(init);
					var iterator = array == null ? null : arrayIterator(array.t);
					if (iterator == null)
						continue;
					var uses = 0;
					var others = false;
					function scan(expression:TypedExpr):Void {
						if (isIteratorCall(expression, local))
							uses++;
						else if (isLocal(expression, local))
							others = true;
						else
							TypedExprTools.iter(expression, scan);
					}
					for (later in index + 1...current.length)
						scan(current[later]);
					if (uses == 0 || others)
						continue;
					var typed = InlinedMapReceiver.withType(local, array.t);
					function retype(expression:TypedExpr):TypedExpr {
						return switch (expression.expr) {
							case TCall(callee, []) if (isIteratorCall(expression, local)):
								var receiver:TypedExpr = {expr: TLocal(typed), pos: callee.pos, t: array.t};
								{expr: TCall({expr: TField(receiver, iterator), pos: callee.pos, t: callee.t}, []), pos: expression.pos, t: expression.t};
							case _: TypedExprTools.map(expression, retype);
						};
					}
					out = current.copy();
					out[index] = {expr: TVar(typed, array), pos: current[index].pos, t: current[index].t};
					for (later in index + 1...out.length)
						out[later] = retype(out[later]);
				case _:
			}
		}
		return out == null ? statements : out;
	}

	static function isLocal(expression:TypedExpr, local:TVar):Bool
		return switch (expression.expr) {
			case TLocal(used): used.id == local.id;
			case _: false;
		};

	/** Whether `expression` is `local.iterator()`. **/
	static function isIteratorCall(expression:TypedExpr, local:TVar):Bool
		return switch (expression.expr) {
			case TCall({expr: TField(receiver, FAnon(_.get() => {name: "iterator"}))}, []): isLocal(receiver, local);
			case _: false;
		};

	/** Whether `type` is a record with only `iterator`. **/
	static function isIterable(type:Type):Bool
		return switch (TypeTools.follow(type)) {
			case TAnonymous(_.get() => {fields: [{name: "iterator"}]}): true;
			case _: false;
		};

	/** `value` without the casts that only make an array an `Iterable`, or null when it is not an array. **/
	static function arrayValue(value:TypedExpr):Null<TypedExpr>
		return switch (value.expr) {
			case _ if (arrayIterator(value.t) != null): value;
			case TCast(inner, null) | TParenthesis(inner) | TMeta(_, inner): arrayValue(inner);
			case _: null;
		};

	/** `iterator` of an array type, or null for another type. **/
	static function arrayIterator(type:Type):Null<FieldAccess>
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, parameters) if (classRef.get().pack.length == 0 && classRef.get().name == "Array"):
				var method = TypeTools.findField(classRef.get(), "iterator");
				method == null ? null : FInstance(classRef, parameters, {get: () -> method, toString: () -> "iterator"});
			case _: null;
		};
}
#end
