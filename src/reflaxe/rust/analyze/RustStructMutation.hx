package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/**
	RustStructMutation

	Why
	- In metal, a `@:rustStruct` class may declare `var` fields (haxe_rust-pfb4). Its values are still
	  plain Rust `Copy` structs, so a method that changes a field must take `&mut self`, and its caller
	  must pass a real place (a `let mut` local, `self`, or a `Vec` element), never a copy.
	- The struct validator, the local-array ownership analyzer, and lowering all need the same answer
	  to "does this method change its receiver" and "which value does this write land in". One owner
	  keeps them from disagreeing, which would either reject valid code or let a write land in a
	  temporary copy that rustc accepts silently.

	What
	- `isMutating(classType, name)`: whether instance method `name` of struct `classType` writes a field
	  of `this` (assignment, compound assignment, `++`/`--`, also through nested struct fields such as
	  `pos.x += 1`), or calls a mutating method on `this` or on a struct field of `this`.
	- `placeRoot(e)`: the value a field-write chain lands in. `ps[i].pos.x` lands in `ps[i]`,
	  `p.vel.y` in `p`, and `holder.pos.x` in `holder.pos` (a field of an ordinary class).

	How
	- The direct writes of every method are found once per class. A method that calls a mutating method
	  of the same class is mutating too (a fixed point over the class). Calls on a nested struct field
	  ask that field's class, which cannot lead back here because struct fields cannot contain their own
	  class.
	- Answers are cached per instance; each compilation creates its own instance.
**/
class RustStructMutation {
	final mutatingByClass:Map<String, Map<String, Bool>> = [];
	final computing:Map<String, Bool> = [];

	public function new() {}

	/** Whether instance method `name` of `@:rustStruct` class `classType` changes its receiver. **/
	public function isMutating(classType:Null<ClassType>, name:String):Bool {
		if (classType == null || !RustStructPolicy.isRustStruct(classType))
			return false;
		var methods = mutatingMethods(classType);
		// The read log's class key (`RustCompiler.declarationKey`).
		if (reflaxe.rust.facts.FactReadLog.enabled && !RustStructPolicy.candidateView)
			reflaxe.rust.facts.FactReadLog.record(StructMutating, classType.pack.join(".") + "." + classType.name, answer(methods));
		return methods.exists(name);
	}

	/** The `struct-mutating` answer: the mutating method names, sorted and joined by `,`. **/
	public static function answer(methods:Map<String, Bool>):String {
		var names = [for (name in methods.keys()) name];
		names.sort(Reflect.compare);
		return names.join(",");
	}

	/** The names of the mutating instance methods of `@:rustStruct` class `classType`. **/
	public function mutatingMethods(classType:ClassType):Map<String, Bool> {
		var key = classKey(classType);
		var known = mutatingByClass.get(key);
		if (known != null)
			return known;
		if (computing.exists(key))
			return [];
		computing.set(key, true);
		// The set is cached for the compilation and logged whole as `struct-mutating` by `isMutating`, so
		// the reads made while computing it (the struct kinds of nested field classes) are not logged.
		reflaxe.rust.facts.FactReadLog.mute();
		var methods:Map<String, TypedExpr> = [];
		for (field in classType.fields.get()) {
			if (!field.kind.match(FMethod(_)))
				continue;
			var expr = reflaxe.rust.TypedFieldBodies.read(classType, field);
			if (expr != null)
				methods.set(field.name, expr);
		}
		var mutating:Map<String, Bool> = [];
		var sameClassCalls:Map<String, Array<String>> = [];
		for (name => expr in methods) {
			var calls:Array<String> = [];
			if (writesThis(expr, classType, calls))
				mutating.set(name, true);
			sameClassCalls.set(name, calls);
		}
		var changed = true;
		while (changed) {
			changed = false;
			for (name => calls in sameClassCalls) {
				if (mutating.exists(name))
					continue;
				for (callee in calls)
					if (mutating.exists(callee)) {
						mutating.set(name, true);
						changed = true;
						break;
					}
			}
		}
		reflaxe.rust.facts.FactReadLog.unmute();
		computing.remove(key);
		mutatingByClass.set(key, mutating);
		return mutating;
	}

	/**
		Whether `body` (a method of `owner`) writes a field of `this` directly or calls a mutating method
		of another struct class on a field of `this`. Calls of `owner`'s own methods on `this` are
		collected in `sameClassCalls` for the fixed point.
	**/
	function writesThis(body:TypedExpr, owner:ClassType, sameClassCalls:Array<String>):Bool {
		var found = false;
		function scan(e:TypedExpr):Void {
			if (found)
				return;
			switch (e.expr) {
				case TBinop(OpAssign | OpAssignOp(_), target, _) if (isStructFieldAccess(target) && isThis(placeRoot(target))):
					found = true;
					return;
				case TUnop(OpIncrement | OpDecrement, _, target) if (isStructFieldAccess(target) && isThis(placeRoot(target))):
					found = true;
					return;
				case TBlock(statements):
					for (statement in withoutFieldHolders(statements))
						scan(statement);
					return;
				case TCall(callee, _):
					switch (unwrap(callee).expr) {
						case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (isThis(placeRoot(receiver))):
							var calledOwner = ownerRef.get();
							if (classKey(calledOwner) == classKey(owner) && isThis(unwrap(receiver)))
								sameClassCalls.push(fieldRef.get().name);
							else if (isMutating(calledOwner, fieldRef.get().name)) {
								found = true;
								return;
							}
						case _:
					}
				case _:
			}
			TypedExprTools.iter(e, scan);
		}
		scan(body);
		return found;
	}

	/**
		The value that a write through `e` lands in: `e` with every field access of a `@:rustStruct`
		value removed from its end, and parentheses and metadata unwrapped.
	**/
	public static function placeRoot(e:TypedExpr):TypedExpr {
		var current = unwrap(e);
		while (true) {
			switch (current.expr) {
				case TField(receiver, FInstance(ownerRef, _, _)) if (RustStructPolicy.isRustStruct(ownerRef.get())):
					current = unwrap(receiver);
				case _:
					return current;
			}
		}
	}

	/** Whether `e` reads a field of a `@:rustStruct` value. **/
	public static function isStructFieldAccess(e:TypedExpr):Bool {
		return switch (unwrap(e).expr) {
			case TField(_, FInstance(ownerRef, _, _)): RustStructPolicy.isRustStruct(ownerRef.get());
			case _: false;
		};
	}

	/**
		Whether evaluating `e` again gives the same value and has no effect: constants, locals, plain
		field reads (no property getters) and index reads of those, `length`, and operators other than
		assignments. An in-place update (`ps[i].x += v`, `ps[i].n++`) reads and then writes its place, so
		the place's index must be such an expression.
	**/
	public static function isSideEffectFree(e:TypedExpr):Bool {
		return switch (e.expr) {
			case TConst(_) | TLocal(_):
				true;
			case TParenthesis(inner) | TMeta(_, inner):
				isSideEffectFree(inner);
			case TCast(inner, null):
				isSideEffectFree(inner);
			case TField(receiver, FInstance(_, _, fieldRef)) | TField(receiver, FAnon(fieldRef)):
				fieldRef.get().kind.match(FVar(AccNormal | AccNo, _)) && isSideEffectFree(receiver);
			case TField({expr: TTypeExpr(_)}, FStatic(_, fieldRef)):
				fieldRef.get().kind.match(FVar(AccNormal | AccNo, _));
			case TArray(array, index):
				isSideEffectFree(array) && isSideEffectFree(index);
			case TBinop(OpAssign | OpAssignOp(_), _, _):
				false;
			case TBinop(_, left, right):
				isSideEffectFree(left) && isSideEffectFree(right);
			case TUnop(OpNeg | OpNot | OpNegBits, false, inner):
				isSideEffectFree(inner);
			case _:
				false;
		};
	}

	/**
		Undoes Haxe's "field holder" for `@:rustStruct` values in one statement list.

		Why
		- Haxe's typer lowers an in-place update whose receiver is not a plain local or `this`, such as
		  `p.pos.x += v`, `ps[i].pos.x *= k`, or `ps[i].n++`, into `var fh = p.pos; fh.x += v;`. For a
		  class reference that is the same update. For a struct value the holder is a copy, so the update
		  would land in the copy and be lost; rustc accepts that without a warning.

		What
		- Each holder declaration followed by its update becomes the update with the holder replaced by
		  its initializer (`p.pos.x += v`), so validation and lowering see the real place. Statements
		  without holders are returned unchanged (the same array when there are none).
		- A user-written `var fh = p.pos;` is not a holder: Haxe gives the generated declaration exactly its
		  initializer's position, while a written declaration spans `var fh = ...`. The typer names the
		  holder `fh`, or `fh1`, `fh2`, ... when `fh` is already taken.

		How
		- The update's position must contain the declaration's (a prefix `++q.v.n` starts before it) and
		  it must write through the holder; the holder must not appear in later statements. Any other shape is left alone, and lowering reports a
		  leftover struct holder as an internal error (`isFieldHolderDeclaration`).
	**/
	public static function withoutFieldHolders(statements:Array<TypedExpr>):Array<TypedExpr> {
		var out:Null<Array<TypedExpr>> = null;
		var index = 0;
		while (index < statements.length) {
			var update = index + 1 < statements.length ? fieldHolderUpdate(statements, index) : null;
			if (update != null) {
				if (out == null)
					out = statements.slice(0, index);
				out.push(update);
				index += 2;
				continue;
			}
			if (out != null)
				out.push(statements[index]);
			index++;
		}
		return out == null ? statements : out;
	}

	/** Whether `e` declares a struct field holder (`var fh = place;` generated by Haxe's typer). **/
	public static function isFieldHolderDeclaration(e:TypedExpr):Bool {
		return switch (e.expr) {
			case TVar(holder, init) if (holder != null && init != null && isHolderName(holder.name) && RustStructPolicy.isRustStructType(holder.t)):
				samePosition(e.pos, init.pos);
			case _:
				false;
		};
	}

	static function fieldHolderUpdate(statements:Array<TypedExpr>, index:Int):Null<TypedExpr> {
		var declaration = statements[index];
		if (!isFieldHolderDeclaration(declaration))
			return null;
		var holder:TVar = null;
		var init:TypedExpr = null;
		switch (declaration.expr) {
			case TVar(v, value):
				holder = v;
				init = value;
			case _:
				return null;
		}
		var update = statements[index + 1];
		if (!containsPosition(update.pos, declaration.pos) || !writesThrough(update, holder))
			return null;
		for (later in index + 2...statements.length)
			if (mentionsLocal(statements[later], holder))
				return null;
		function replace(e:TypedExpr):TypedExpr {
			return switch (e.expr) {
				case TLocal(v) if (v.id == holder.id): init;
				case _: TypedExprTools.map(e, replace);
			};
		}
		return replace(update);
	}

	static function writesThrough(update:TypedExpr, holder:TVar):Bool {
		var target = switch (unwrap(update).expr) {
			case TBinop(OpAssign | OpAssignOp(_), lhs, _): lhs;
			case TUnop(OpIncrement | OpDecrement, _, operand): operand;
			case _: null;
		};
		if (target == null || !isStructFieldAccess(target))
			return false;
		return switch (placeRoot(target).expr) {
			case TLocal(v): v.id == holder.id;
			case _: false;
		};
	}

	static function mentionsLocal(e:TypedExpr, local:TVar):Bool {
		var found = false;
		function scan(node:TypedExpr):Void {
			if (found)
				return;
			switch (node.expr) {
				case TLocal(v) if (v.id == local.id):
					found = true;
					return;
				case _:
			}
			TypedExprTools.iter(node, scan);
		}
		scan(e);
		return found;
	}

	static function samePosition(a:haxe.macro.Expr.Position, b:haxe.macro.Expr.Position):Bool {
		#if macro
		var left = haxe.macro.Context.getPosInfos(a);
		var right = haxe.macro.Context.getPosInfos(b);
		return left.file == right.file && left.min == right.min && left.max == right.max;
		#else
		return false;
		#end
	}

	/** Whether `outer` spans `inner` (same file). **/
	static function containsPosition(outer:haxe.macro.Expr.Position, inner:haxe.macro.Expr.Position):Bool {
		#if macro
		var left = haxe.macro.Context.getPosInfos(outer);
		var right = haxe.macro.Context.getPosInfos(inner);
		return left.file == right.file && left.min <= right.min && left.max >= right.max;
		#else
		return false;
		#end
	}

	/** `fh`, or `fh` followed by digits: the names Haxe's typer gives a field holder. **/
	static function isHolderName(name:String):Bool {
		if (!StringTools.startsWith(name, "fh"))
			return false;
		for (index in 2...name.length) {
			var code = name.charCodeAt(index);
			if (code < "0".code || code > "9".code)
				return false;
		}
		return true;
	}

	static function isThis(e:TypedExpr):Bool {
		return unwrap(e).expr.match(TConst(TThis));
	}

	static function unwrap(e:TypedExpr):TypedExpr {
		return switch (e.expr) {
			case TParenthesis(inner) | TMeta(_, inner): unwrap(inner);
			case _: e;
		};
	}

	static function classKey(classType:ClassType):String {
		return classType.module + ":" + classType.pack.join(".") + "." + classType.name;
	}
}
#end
