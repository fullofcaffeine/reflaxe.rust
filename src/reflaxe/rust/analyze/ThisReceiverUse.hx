package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.Binop;
import haxe.macro.Expr.Unop;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	ThisReceiverUse

	Why
	- A portable class instance is a shared cell (`HxRef<T>`), and a generated instance method receives
	  that cell by reference (`self_: &HxRefCell<T>`). Turning the reference back into an owned
	  `HxRef<T>` (`self_.self_ref()`) costs a weak-pointer upgrade plus a reference-count increment and
	  decrement on every call (haxe_rust-epo4).
	- Most methods only read or write fields of `this` and call other methods on `this`. Each of those
	  works through the borrowed cell, so for them the owned handle is pure overhead.
	- A field read takes the cell's read lock. A run of plain field reads such as `x * x + y * y`
	  takes one lock per read even though no other code can run between the reads.

	What
	- `needsOwnedReference(body)`: whether a method body uses `this` in a way that needs an owned
	  `HxRef<T>`: as a value (returned, stored, passed, compared, cast, boxed into `Dynamic`), captured by
	  a function literal, as a bound method value (including a `dynamic` method read or assigned as a
	  value), or through an extern member.
	- `callsThroughTrait(body, hasSlot)`: whether a default method can use just the class trait.
	- `sharedReadGuardFieldCount(e, ...)`: the number of `this` field reads in `e` when `e` is an
	  expression that one read lock can cover, or `-1` when it is not.

	How
	- Each decision comes from the typed Haxe AST before lowering.
	- `needsOwnedReference` accepts `this` only as the direct receiver of a field access or of a method
	  call on a generated class. Lowering emits those through the borrowed cell
	  (`self_.borrow()`, `self_.borrow_mut()`, `C::m(self_, ..)`). Every other occurrence answers true,
	  so an unknown shape keeps the owned handle.
	- `sharedReadGuardFieldCount` admits only operators, literals, plain scalar locals, and reads of
	  physical `Int`/`Float`/`Bool` fields of `this`. None of these runs user code (no call, property
	  accessor, assignment, closure, or `Dynamic` operation), so holding one read guard while the whole
	  expression evaluates can never block a write to the same object or show a stale value.
**/
class ThisReceiverUse {
	/**
		Whether a method body needs `this` as an owned `HxRef<T>`.

		The receiver must match lowering's own `this` test exactly (`TConst(TThis)` with no wrapper), so a
		parenthesized or cast `this` counts as a value use.
	**/
	public static function needsOwnedReference(body:Null<TypedExpr>):Bool {
		if (body == null)
			return false;
		var owned = false;

		function scan(e:TypedExpr):Void {
			if (owned)
				return;
			switch (e.expr) {
				case TConst(TThis):
					// `this` as a value.
					owned = true;
				case TFunction(fn):
					// A function literal captures an owned handle to reach `this` (or `super`).
					if (usesReceiver(fn.expr))
						owned = true;
				case TCall({expr: TField(obj, FInstance(clsRef, _, cfRef))}, args) if (isThis(obj) && isBorrowableMethodCall(clsRef.get(), cfRef.get())):
					for (arg in args)
						scan(arg);
				case TField(obj, FInstance(clsRef, _, cfRef)) if (isThis(obj)):
					if (!isBorrowableField(clsRef.get(), cfRef.get()))
						owned = true;
				case _:
					TypedExprTools.iter(e, scan);
			}
		}

		scan(body);
		return owned;
	}

	/**
		Whether a method can use the declaring class trait as its receiver.

		Why / What / How
		- A shared body must call the most derived implementation, even on a concrete child.
		- Admit direct calls on `this` that the class trait can dispatch. A field, captured
		  receiver, `super`, or an owned value still needs the concrete cell.
		- Keep receiver-independent methods on their existing path. This rule only shares
		  bodies that call through the receiver, where fixing the base type would be wrong.
	**/
	public static function callsThroughTrait(body:TypedExpr, hasSlot:(ClassType, ClassField) -> Bool):Bool {
		var valid = true;
		var callsReceiver = false;
		function scan(e:TypedExpr):Void {
			if (!valid)
				return;
			switch (e.expr) {
				case TCall({expr: TField(obj, FInstance(cls, _, method))}, args) if (isThis(obj)):
					valid = hasSlot(cls.get(), method.get());
					callsReceiver = true;
					for (arg in args)
						scan(arg);
				case TConst(TThis | TSuper):
					valid = false;
				case TFunction(fn):
					valid = !usesReceiver(fn.expr);
				case _:
					TypedExprTools.iter(e, scan);
			}
		}
		scan(body);
		return valid && callsReceiver;
	}

	/**
		The number of `this` field reads in `e` when one read guard on `this` can serve all of them, or `-1`.

		`isPhysicalField` answers whether a field has storage in the class struct (not a property
		accessor). `isPlainLocal` answers whether a local is an ordinary Rust local that lowering reads by
		name (not a shared captured cell or an inlined substitution).
	**/
	public static function sharedReadGuardFieldCount(e:TypedExpr, isPhysicalField:(ClassType, ClassField) -> Bool, isPlainLocal:TVar->Bool):Int {
		var fieldReads = 0;

		function admit(x:TypedExpr):Bool {
			return switch (x.expr) {
				case TParenthesis(inner):
					admit(inner);
				case TBinop(op, left, right):
					isPlainScalarType(x.t) && isPureOperator(op) && admit(left) && admit(right);
				case TUnop(op, false, inner):
					isPlainScalarType(x.t) && isPureUnop(op) && admit(inner);
				case TConst(TInt(_) | TFloat(_) | TBool(_)):
					true;
				case TLocal(v):
					isPlainScalarType(x.t) && isPlainScalarType(v.t) && isPlainLocal(v);
				case TField(obj, FInstance(clsRef, _, cfRef)) if (isThis(obj)):
					var cls = clsRef.get();
					var cf = cfRef.get();
					var readable = cls != null && cf != null && !cls.isExtern && isPlainScalarType(x.t) && isPlainScalarType(cf.type) && switch (cf.kind) {
						case FVar(AccNormal | AccNo, _): isPhysicalField(cls, cf);
						case _: false;
					};
					if (readable)
						fieldReads++;
					readable;
				case _:
					false;
			}
		}

		return admit(e) ? fieldReads : -1;
	}

	static function isThis(e:TypedExpr):Bool {
		return switch (e.expr) {
			case TConst(TThis): true;
			case _: false;
		};
	}

	/** Whether `e` mentions `this` or `super` anywhere. **/
	static function usesReceiver(e:TypedExpr):Bool {
		var used = false;
		function scan(x:TypedExpr):Void {
			if (used)
				return;
			switch (x.expr) {
				case TConst(TThis) | TConst(TSuper):
					used = true;
				case _:
					TypedExprTools.iter(x, scan);
			}
		}
		scan(e);
		return used;
	}

	/** A read or write of a field of `this`, including a property accessor call and a function-typed field. **/
	static function isBorrowableField(cls:Null<ClassType>, cf:Null<ClassField>):Bool {
		if (cls == null || cf == null || cls.isExtern)
			return false;
		return switch (cf.kind) {
			case FVar(_, _): true;
			case FMethod(_): false;
		};
	}

	/**
		A direct call of a method of a generated class, or of a function stored in a field. Lowering emits
		`C::m(self_, ..)`; a `dynamic` method call goes through the generated `C::m` that reads the
		replaceable function from its field.
	**/
	static function isBorrowableMethodCall(cls:Null<ClassType>, cf:Null<ClassField>):Bool {
		if (cls == null || cf == null || cls.isExtern)
			return false;
		return switch (cf.kind) {
			case FMethod(MethNormal | MethInline | MethDynamic): true;
			case FVar(_, _): true;
			case FMethod(MethMacro): false;
		};
	}

	static function isPureOperator(op:Binop):Bool {
		return switch (op) {
			case OpAdd | OpSub | OpMult | OpDiv | OpMod | OpEq | OpNotEq | OpGt | OpGte | OpLt | OpLte | OpAnd | OpOr | OpXor | OpShl | OpShr | OpUShr
				| OpBoolAnd | OpBoolOr:
				true;
			case _:
				false;
		};
	}

	static function isPureUnop(op:Unop):Bool {
		return switch (op) {
			case OpNeg | OpNot | OpNegBits: true;
			case _: false;
		};
	}

	/**
		Whether `t` is exactly `Int`, `Float`, or `Bool`: not `Null<T>`, not an abstract over them (such
		as `UInt`), and not an unresolved type. Haxe's `follow` removes `Null<T>`, so typedefs and
		monomorphs are followed one level at a time.
	**/
	static function isPlainScalarType(t:Type):Bool {
		var current = t;
		while (true) {
			switch (current) {
				case TAbstract(ref, params):
					var abs = ref.get();
					return params.length == 0 && abs.pack.length == 0 && abs.module == "StdTypes"
						&& (abs.name == "Int" || abs.name == "Float" || abs.name == "Bool");
				case TMono(ref):
					var inner = ref.get();
					if (inner == null)
						return false;
					current = inner;
				case TType(_, _):
					current = TypeTools.follow(current, true);
				case TLazy(f):
					current = f();
				case _:
					return false;
			}
		}
	}
}
#end
