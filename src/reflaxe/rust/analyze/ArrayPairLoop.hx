package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	Turns `for (index => item in array)` into a loop that counts (haxe_rust-ytik).

	Why
	- Haxe types this loop as `var it = new ArrayKeyValueIterator(array)` with `hasNext()` and `next()` calls. Each
	  `next()` makes a record of the index and the item, only to read both fields at once. In Rust that record is
	  shared memory with a lock and a text key per field, and it cannot hold a value struct.
	- Haxe's own iterator avoids the record with `inline` methods. The Rust library cannot have those: see
	  `std/rust/_std/haxe/iterators/ArrayIterator.hx`.

	What
	- `rewrite(block)` changes the block in place to the code that Haxe's inline methods give:
	  `var _g_current = 0; var _g_array = array; while (_g_current < _g_array.length) { var item = _g_array[_g_current];
	  var index = _g_current; ++_g_current; ... }`. The length is read again each time, so the loop sees added items.
	- Lowering turns most of these into `for (index, item) in (0..i32::MAX).zip(array.iter_borrowed())`.
	- An iterator that a program stores or passes on keeps its type.

	How
	- The two locals that Haxe made for the iterator and for the record are free afterwards. The array and the counter
	  take their ids, so no new ids are needed and the analysis and lowering get the same tree.
**/
class ArrayPairLoop {
	/**
		Gives a loop at the end of a function's body its own block again. Haxe merges the block of a `for` loop that
		is the whole body into it, after the field initialisers of a constructor. Lowering does not look there.
	**/
	public static function separate(body:TypedExpr):Void {
		switch (body.expr) {
			case TBlock(statements) if (statements.length >= 2):
				var last = statements.length - 1;
				if (!statements[last].expr.match(TWhile(_, _, true)))
					return;
				var first = last;
				while (first > 0 && last - first < 2 && isLoopLocal(statements[first - 1]))
					first--;
				if (first == last)
					return;
				var loop = statements.slice(first);
				body.expr = TBlock(statements.slice(0, first).concat([{expr: TBlock(loop), t: body.t, pos: statements[last].pos}]));
			case _:
		}
	}

	static function isLoopLocal(statement:TypedExpr):Bool
		return switch (statement.expr) {
			case TVar(local, _): StringTools.startsWith(local.name, "_g");
			case _: false;
		};

	/** Changes `block` when it is such a loop. A changed block no longer matches, so a second call does nothing. **/
	public static function rewrite(block:TypedExpr):Void {
		switch (block.expr) {
			case TBlock([{expr: TVar(iterator, made)}, loop]) if (made != null):
				var array = iteratedArray(made);
				if (array == null)
					return;
				switch (loop.expr) {
					case TWhile(condition, body, true):
						switch (body.expr) {
							case TBlock(statements) if (statements.length >= 3):
								rewriteLoop(block, iterator, array, loop, condition, body, statements);
							case _:
						}
					case _:
				}
			case _:
		}
	}

	static function rewriteLoop(block:TypedExpr, iterator:TVar, array:TypedExpr, loop:TypedExpr, condition:TypedExpr, body:TypedExpr,
			statements:Array<TypedExpr>):Void {
		var pair = switch (statements[0].expr) {
			case TVar(local, next) if (next != null && isCallOn(next, iterator, "next")): local;
			case _: return;
		};
		var index = pairRead(statements[1], pair, "key");
		var item = pairRead(statements[2], pair, "value");
		var length = arrayLength(array.t);
		if (index == null || item == null || length == null || !isCallOn(condition, iterator, "hasNext"))
			return;
		// A hand-written loop can use the iterator or the pair again.
		if (Lambda.exists(statements.slice(3), statement -> mentions(statement, iterator) || mentions(statement, pair)))
			return;
		var int = index.read.t;
		var held = local(iterator, "_g_array", array.t);
		var counter = local(pair, "_g_current", int);
		function at(expression:TypedExprDef, type:Type, near:TypedExpr):TypedExpr
			return {expr: expression, t: type, pos: near.pos};
		function use(variable:TVar, near:TypedExpr):TypedExpr
			return at(TLocal(variable), variable.t, near);
		var size = at(TField(use(held, condition), length), int, condition);
		var counted = [
			at(TVar(item.local, at(TArray(use(held, item.read), use(counter, item.read)), item.read.t, item.read)), statements[2].t, statements[2]),
			at(TVar(index.local, use(counter, index.read)), statements[1].t, statements[1]),
			at(TUnop(OpIncrement, false, use(counter, statements[0])), int, statements[0])
		].concat(statements.slice(3));
		var test = at(TBinop(OpLt, use(counter, condition), size), condition.t, condition);
		block.expr = TBlock([
			at(TVar(counter, at(TConst(TInt(0)), int, condition)), statements[0].t, condition),
			at(TVar(held, array), statements[0].t, array),
			at(TWhile(test, at(TBlock(counted), body.t, body), true), loop.t, loop)
		]);
	}

	/** The array in `new ArrayKeyValueIterator(array)`. **/
	static function iteratedArray(made:TypedExpr):Null<TypedExpr>
		return switch (made.expr) {
			case TMeta(_, inner) | TParenthesis(inner): iteratedArray(inner);
			// `items.keyValueIterator()` on a field: `{ var _this = items; new ArrayKeyValueIterator(_this); }`.
			case TBlock([{expr: TVar(local, array)}, last]) if (array != null):
				var inner = iteratedArray(last);
				switch (inner == null ? null : inner.expr) {
					case TLocal(used) if (used.id == local.id): array;
					case _: null;
				}
			case TNew(_.get() => {module: "haxe.iterators.ArrayKeyValueIterator"}, _, [array]): array;
			case _: null;
		};

	static function isCallOn(call:TypedExpr, receiver:TVar, method:String):Bool
		return switch (call.expr) {
			case TMeta(_, inner) | TParenthesis(inner): isCallOn(inner, receiver, method);
			case TCall({expr: TField({expr: TLocal(local)}, FInstance(_, _, field))}, []): local.id == receiver.id && field.get().name == method;
			case _: false;
		};

	/** `var local = pair.name;` **/
	static function pairRead(statement:TypedExpr, pair:TVar, name:String):Null<{local:TVar, read:TypedExpr}>
		return switch (statement.expr) {
			case TVar(local, read) if (read != null):
				switch (read.expr) {
					case TField({expr: TLocal(source)}, FAnon(field)) if (source.id == pair.id && field.get().name == name): {local: local, read: read};
					case _: null;
				}
			case _: null;
		};

	static function mentions(expression:TypedExpr, variable:TVar):Bool {
		var found = false;
		function look(part:TypedExpr):Void
			switch (part.expr) {
				case TLocal(used) if (used.id == variable.id): found = true;
				case _: TypedExprTools.iter(part, look);
			}
		look(expression);
		return found;
	}

	static function arrayLength(type:Type):Null<FieldAccess>
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, parameters) if (classRef.get().module == "Array"):
				var length = Lambda.find(classRef.get().fields.get(), field -> field.name == "length");
				length == null ? null : FInstance(classRef, parameters, {get: () -> length, toString: () -> "length"});
			case _: null;
		};

	static function local(from:TVar, name:String, type:Type):TVar
		return {
			id: from.id,
			name: name,
			t: type,
			capture: from.capture,
			extra: from.extra,
			meta: from.meta,
			isStatic: from.isStatic
		};
}
#end
