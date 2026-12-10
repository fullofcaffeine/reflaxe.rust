package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	The locals of one function body that may be stored as a plain Rust `Vec` (haxe_rust-wmo1).
**/
typedef LocalArrayOwnership = {
	/** Ids of qualifying `TVar` locals. **/
	var owned:Map<Int, Bool>;

	/** Owned locals written by an index assignment or `push`, which need `let mut`. **/
	var mutated:Map<Int, Bool>;

	/** Owned comprehension temporaries whose only other use is being moved out as a block's last value. **/
	var movedOut:Map<Int, Bool>;

	/** Owned comprehension temporary id -> id of the owned local it moves into. **/
	var movedInto:Map<Int, Int>;

	/** Every `TVar` of a plain array type in the body (owned or not): its declaration expression and local. **/
	var declarations:Array<{expr:TypedExpr, local:TVar}>;
}

/**
	Finds local arrays that never get a second name.

	Why
	- A Haxe `Array` has reference semantics, so the compiler stores it in shared runtime storage
	  (`hxrt::array::Array`: an `Arc` and a lock). Every element access then takes the lock. An array that
	  is created in a function and is only ever indexed, measured, and pushed to through its one local
	  cannot be observed through a second name, so a plain `Vec` gives the same results without the lock.

	What
	- A candidate is a `TVar` of exactly `Array<T>` (typedefs followed; abstracts, including `Null<T>`,
	  do not qualify) with a non-nullable element type, initialized by an array literal, `new Array()`, or
	  a block whose last value moves out another candidate declared in that block (the shape Haxe gives
	  `[for ...]` comprehensions).
	- A candidate stays owned only if every use of it, in the function that declares it, is one of: an
	  index read, an index assignment, a `length` read, a `push(x)` call, or (for the comprehension
	  temporary) the move out of its block. In metal, a field write or a mutating method call on a
	  `@:rustStruct` element (`ps[i].pos.x += 1`, `ps[i].step()`) is an index use that changes the array
	  (haxe_rust-pfb4). Every other use escapes: a second name, an argument, a return,
	  a capture by a nested function, a comparison, a cast, any other method, `length` assignment, compound
	  index assignment, and increment or decrement of an element.
	- A comprehension temporary and the local it moves into are owned together or not at all.

	How
	- One walk over the body records candidates and escapes. Uses are judged by their exact typed shape;
	  `TParenthesis` and `TMeta` wrappers are transparent. The function depth of each declaration is
	  recorded, so a use from a nested function escapes.
	- The answer is only a proposal. Lowering accepts it only through the saved representation decision,
	  and a use that reaches the general local-read path is an internal compiler error.
**/
class LocalArrayOwnershipAnalyzer {
	public static function analyze(body:TypedExpr, ?mutation:RustStructMutation):LocalArrayOwnership {
		var candidateDepth:Map<Int, Int> = [];
		var escaped:Map<Int, Bool> = [];
		var mutated:Map<Int, Bool> = [];
		// Comprehension temporary id -> id of the local it moves into, and the reverse.
		var moveTarget:Map<Int, Int> = [];
		var moveSource:Map<Int, Int> = [];
		var declarations:Array<{expr:TypedExpr, local:TVar}> = [];

		function candidateAt(e:TypedExpr):Null<Int> {
			return switch (unwrap(e).expr) {
				case TLocal(v) if (v != null && candidateDepth.exists(v.id)):
					v.id;
				case _:
					null;
			}
		}

		function use(id:Int, depth:Int):Void {
			if (candidateDepth.get(id) != depth)
				escaped.set(id, true);
		}

		// A write through a `@:rustStruct` element (`ps[i].x = v`, `ps[i].pos.x += v`) or a mutating call
		// on one changes the array in place, so it needs `let mut`. The element read itself is visited as
		// an ordinary index use.
		function markStructElementChange(target:TypedExpr):Void {
			switch (RustStructMutation.placeRoot(target).expr) {
				case TArray(array, _) if (candidateAt(array) != null):
					mutated.set(candidateAt(array), true);
				case _:
			}
		}

		// Declared first so the helpers below (which recurse through it) and the walk can refer to each other.
		var visit:(TypedExpr, Int) -> Void = null;

		function movedCandidateOfBlock(init:TypedExpr):Null<Int> {
			return switch (unwrap(init).expr) {
				case TBlock(exprs) if (exprs.length > 0):
					// The block's own declarations are not known yet; check the shape first.
					var tail = unwrap(exprs[exprs.length - 1]);
					switch (tail.expr) {
						case TLocal(g) if (g != null && declaresCandidate(exprs, g)):
							g.id;
						case _:
							null;
					}
				case _:
					null;
			}
		}

		function visitBlockExceptTail(init:TypedExpr, depth:Int):Void {
			switch (unwrap(init).expr) {
				case TBlock(exprs):
					for (index in 0...exprs.length - 1)
						visit(exprs[index], depth);
				case _:
			}
		}

		// Marks the candidate written by a compound assignment or increment (through an element, a field,
		// or the local itself) as escaped and visits the rest of the target. Returns false when the target
		// does not involve a candidate, so the caller visits it normally.
		function escapeWriteTarget(target:TypedExpr, depth:Int):Bool {
			switch (unwrap(target).expr) {
				case TArray(array, index) if (candidateAt(array) != null):
					escaped.set(candidateAt(array), true);
					visit(index, depth);
					return true;
				case TField(owner, _) if (candidateAt(owner) != null):
					escaped.set(candidateAt(owner), true);
					return true;
				case TLocal(_) if (candidateAt(target) != null):
					escaped.set(candidateAt(target), true);
					return true;
				case _:
					return false;
			}
		}

		visit = function(e:TypedExpr, depth:Int):Void {
			if (e == null)
				return;
			switch (e.expr) {
				case TVar(v, _) if (v != null && isPlainArrayType(v.t)):
					declarations.push({expr: e, local: v});
				case _:
			}
			switch (e.expr) {
				case TVar(v, init) if (v != null && init != null && isPlainArrayType(v.t)):
					var moved = movedCandidateOfBlock(init);
					if (moved != null) {
						visitBlockExceptTail(init, depth);
						// Declared after its initializer is visited, so the temporary is already known.
						candidateDepth.set(v.id, depth);
						moveTarget.set(moved, v.id);
						moveSource.set(v.id, moved);
					} else {
						visit(init, depth);
						if (isCandidateInitializer(init))
							candidateDepth.set(v.id, depth);
					}
				case TBinop(OpAssign, lhs, rhs):
					switch (unwrap(lhs).expr) {
						case TArray(array, index) if (candidateAt(array) != null):
							var id = candidateAt(array);
							use(id, depth);
							mutated.set(id, true);
							visit(index, depth);
							visit(rhs, depth);
						case TField(owner, _) if (candidateAt(owner) != null):
							// `array.length = n` (and any other field write) is not in the first slice.
							escaped.set(candidateAt(owner), true);
							visit(rhs, depth);
						case TLocal(_) if (candidateAt(lhs) != null):
							// Reassigning the local would need a proof for both values.
							escaped.set(candidateAt(lhs), true);
							visit(rhs, depth);
						case _:
							if (RustStructMutation.isStructFieldAccess(lhs))
								markStructElementChange(lhs);
							visit(lhs, depth);
							visit(rhs, depth);
					}
				case TBinop(OpAssignOp(_), lhs, rhs):
					// `v[i] op= x`, `v.length op= x`, and `v op= x` are not in the first slice.
					if (RustStructMutation.isStructFieldAccess(lhs))
						markStructElementChange(lhs);
					if (!escapeWriteTarget(lhs, depth))
						visit(lhs, depth);
					visit(rhs, depth);
				case TUnop(OpIncrement | OpDecrement, _, operand):
					if (RustStructMutation.isStructFieldAccess(operand))
						markStructElementChange(operand);
					if (!escapeWriteTarget(operand, depth))
						visit(operand, depth);
				case TArray(array, index) if (candidateAt(array) != null):
					use(candidateAt(array), depth);
					visit(index, depth);
				case TField(owner, access) if (candidateAt(owner) != null):
					var id = candidateAt(owner);
					if (fieldName(access) == "length")
						use(id, depth);
					else
						escaped.set(id, true);
				case TCall(callee, args):
					var pushed:Null<Int> = switch (unwrap(callee).expr) {
						case TField(owner, access) if (candidateAt(owner) != null && fieldName(access) == "push" && args.length == 1):
							candidateAt(owner);
						case _:
							null;
					}
					if (pushed != null) {
						use(pushed, depth);
						mutated.set(pushed, true);
					} else {
						if (mutation != null)
							switch (unwrap(callee).expr) {
								case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
									markStructElementChange(receiver);
								case _:
							}
						visit(callee, depth);
					}
					for (arg in args)
						visit(arg, depth);
				case TFunction(fn):
					visit(fn.expr, depth + 1);
				case TBlock(statements):
					// Haxe's `@:rustStruct` field holders (`var fh = ps[i].pos; fh.x += v;`) are visited as the
					// element update they stand for (haxe_rust-pfb4).
					for (statement in RustStructMutation.withoutFieldHolders(statements))
						visit(statement, depth);
				case TLocal(v) if (v != null && candidateDepth.exists(v.id)):
					escaped.set(v.id, true);
				case _:
					TypedExprTools.iter(e, child -> visit(child, depth));
			}
		};

		visit(body, 0);

		// A comprehension temporary and its target qualify together.
		var changed = true;
		while (changed) {
			changed = false;
			for (source => target in moveTarget) {
				if (escaped.exists(source) != escaped.exists(target)) {
					escaped.set(source, true);
					escaped.set(target, true);
					changed = true;
				}
			}
		}

		var owned:Map<Int, Bool> = [];
		var movedOut:Map<Int, Bool> = [];
		var movedInto:Map<Int, Int> = [];
		for (id in candidateDepth.keys()) {
			if (escaped.exists(id))
				continue;
			owned.set(id, true);
			if (moveTarget.exists(id)) {
				movedOut.set(id, true);
				movedInto.set(id, moveTarget.get(id));
			}
		}
		var ownedMutated:Map<Int, Bool> = [];
		for (id in mutated.keys())
			if (owned.exists(id))
				ownedMutated.set(id, true);
		return {
			owned: owned,
			mutated: ownedMutated,
			movedOut: movedOut,
			movedInto: movedInto,
			declarations: declarations
		};
	}

	/**
		True for exactly `Array<T>` with a non-nullable `T`, where neither the array nor the element is
		`Null<...>`. Typedefs and monomorphs are followed; other abstracts are not.

		Haxe's own `follow` also unwraps `Null<T>`, so nullability is checked on the unfollowed types first.
	**/
	public static function isPlainArrayType(t:Type):Bool {
		if (mayBeNull(t))
			return false;
		return switch (TypeTools.follow(t)) {
			case TInst(classRef, [element]):
				var cls = classRef.get();
				cls.pack.length == 0 && cls.name == "Array" && !mayBeNull(element);
			case _:
				false;
		}
	}

	/**
		Whether `t` is `Null<...>`, looking through typedefs, monomorphs, and lazy types one step at a time.
		An unresolved monomorph or an unexpectedly long chain counts as possibly null, so such arrays stay on
		the shared runtime representation.
	**/
	static function mayBeNull(t:Type):Bool {
		var current = t;
		for (_ in 0...256) {
			switch (current) {
				case TAbstract(absRef, _):
					// The printed path is the package and name joined with `.`, so this is `Null` in the root package.
					return absRef.toString() == "Null";
				case TMono(ref):
					var bound = ref.get();
					if (bound == null)
						return true;
					current = bound;
				case TLazy(resolve):
					current = resolve();
				case TType(defRef, params):
					var def = defRef.get();
					current = TypeTools.applyTypeParameters(def.type, def.params, params);
				case _:
					return false;
			}
		}
		return true;
	}

	static function isCandidateInitializer(init:TypedExpr):Bool {
		return switch (unwrap(init).expr) {
			case TArrayDecl(_):
				true;
			case TNew(classRef, _, args):
				var cls = classRef.get();
				cls.pack.length == 0 && cls.name == "Array" && args.length == 0;
			case _:
				false;
		}
	}

	/** True when `exprs` declares `g` at its top level with a candidate initializer. **/
	static function declaresCandidate(exprs:Array<TypedExpr>, g:TVar):Bool {
		for (expr in exprs) {
			switch (unwrap(expr).expr) {
				case TVar(v, init) if (v.id == g.id):
					return init != null && isPlainArrayType(v.t) && isCandidateInitializer(init);
				case _:
			}
		}
		return false;
	}

	static function fieldName(access:FieldAccess):Null<String> {
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field) | FAnon(field) | FClosure(_, field): field.get().name;
			case FDynamic(name): name;
			case FEnum(_, field): field.name;
		}
	}

	static function unwrap(e:TypedExpr):TypedExpr {
		var current = e;
		while (current != null) {
			switch (current.expr) {
				case TParenthesis(inner) | TMeta(_, inner):
					current = inner;
				case _:
					return current;
			}
		}
		return current;
	}
}
#end
