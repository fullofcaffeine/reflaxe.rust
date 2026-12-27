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
	- Within one statement list, such a local is declared as the array, and `it.iterator()` becomes
	  `new ArrayIterator(it)`, which is what Haxe itself writes for the iterator of an array.
	- A local that the code uses in any other way is left alone, and so is an `Iterable<Float>` that holds an
	  `Array<Int>`, whose elements need a conversion. Without such a local the same list is returned.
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
					if (iterator == null || iteratedElement(local.t) != iteratedElement(array.t))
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
								var made = TNew(iterator.type, iterator.arguments, [{expr: TLocal(typed), pos: callee.pos, t: array.t}]);
								var value = {expr: made, pos: expression.pos, t: TInst(iterator.type, iterator.arguments)};
								{expr: TCast(value, null), pos: expression.pos, t: expression.t};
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

	/** The iterator class of an array type, or null for another type. **/
	static function arrayIterator(type:Type):Null<{type:Ref<ClassType>, arguments:Array<Type>}>
		return switch (TypeTools.follow(type)) {
			case TInst(_.get() => {pack: [], name: "Array"}, arguments):
				switch (iteratorResult(type)) {
					case TInst(iterator, _): {type: iterator, arguments: arguments};
					case _: null;
				}
			case _: null;
		};

	/** What `iterator()` of `type` returns, or null. **/
	static function iteratorResult(type:Type):Null<Type> {
		var result = methodResult(type, "iterator");
		return result == null ? null : TypeTools.follow(result);
	}

	/** The text of the element type of an `Iterable` or an array. `follow` would make `Null<Float>` a `Float`. **/
	static function iteratedElement(type:Type):Null<String> {
		var iterator = iteratorResult(type);
		var element = iterator == null ? null : methodResult(iterator, "next");
		return element == null ? null : TypeTools.toString(element);
	}

	static function methodResult(type:Type, name:String):Null<Type> {
		var method = switch (TypeTools.follow(type)) {
			case TInst(classRef, arguments):
				var field = TypeTools.findField(classRef.get(), name);
				field == null ? null : TypeTools.applyTypeParameters(field.type, classRef.get().params, arguments);
			case TAnonymous(record):
				var field = Lambda.find(record.get().fields, field -> field.name == name);
				field == null ? null : field.type;
			case _: null;
		};
		return method == null ? null : switch (TypeTools.follow(method)) {
			case TFun([], result): result;
			case _: null;
		};
	}
}
#end
