package reflaxe.rust.lower;

import reflaxe.rust.ast.RustAST.RustExpr;
import reflaxe.rust.ast.RustAST.RustMatchArm;
import reflaxe.rust.ast.RustAST.RustOriginTools;
import reflaxe.rust.ast.RustAST.RustStmt;
import reflaxe.rust.ast.RustPathAnalysis;

/**
	Runs an operation on an array field inside the borrow of its object (haxe_rust-sckw).

	Why
	- Reading the field `items` gives `{ let __b = self_.borrow(); __b.items.clone() }`: Haxe arrays are shared
	  handles, so a read copies the handle. For `items.length` or `items[i]` the copy is thrown away at once, and
	  its two atomic counter updates cost more than the operation.

	What
	- `{ let __b = self_.borrow(); __b.items.clone() }.len()` becomes `{ let __b = self_.borrow(); __b.items.len() }`.
	- Only for operations of `hxrt::array::Array` that take `&self` and run no Haxe code, and only when the
	  arguments run no code that can take a lock. The object is locked while the arguments run, and a second
	  lock on it could wait for a writer that itself waits for the first one.

	How
	- The caller knows from the Haxe type that the receiver is an array. This class only looks at the Rust
	  form of the receiver and the arguments, and returns the ordinary call for any other form.
**/
class BorrowedArrayField {
	/** The operations that run no Haxe code. `sort`, `contains` and other searches compare elements, so they stay out. **/
	static final OPERATIONS = ["len", "get", "set_haxe", "push", "pop", "shift", "unshift", "insert", "reverse"];

	/** The names of the locals in a field read. An argument that uses one of them would change its meaning inside. **/
	static final READ_LOCALS = ["__b", "__hx_recv"];

	/** `call`, or the same operation done inside the borrow. `call` must be an operation of a Haxe array. **/
	public static function call(call:RustExpr):RustExpr {
		switch (call) {
			case ECall(EField(receiver, member), args) if (member.isPlain() && OPERATIONS.contains(member.identifier.name)):
				switch (RustOriginTools.withoutExpressionOrigin(receiver)) {
					case EBlock({stmts: stmts, tail: tail}) if (tail != null && isFieldRead(stmts) && Lambda.foreach(args, takesNoLock)):
						switch (RustOriginTools.withoutExpressionOrigin(tail)) {
							case ECall(EField(field = EField(EPath(guard), _), clone), []) if (RustPathAnalysis.matchesPlainMember(clone, "clone")
								&& RustPathAnalysis.localIdentifierName(guard) == "__b"):
								return EBlock({stmts: stmts, tail: ECall(EField(field, member), args)});
							case _:
						}
					case _:
				}
			case _:
		}
		return call;
	}

	/** Whether the statements are `let __b = object.borrow();`, after an optional local for the object. **/
	static function isFieldRead(stmts:Array<RustStmt>):Bool {
		for (index => stmt in stmts)
			switch (stmt) {
				case RLet("__b", false, null, ECall(EField(_, borrow), [])) if (index == stmts.length - 1
					&& RustPathAnalysis.matchesPlainMember(borrow, "borrow")):
				case RLet("__hx_recv", false, null, _) if (index == 0 && stmts.length == 2):
				case _:
					return false;
			}
		return stmts.length > 0;
	}

	/** Whether evaluating the expression can take no lock. It answers no for every form it does not know. **/
	public static function takesNoLock(expr:RustExpr):Bool {
		return switch (expr) {
			case EOrigin(_, inner) | ECast(inner, _): takesNoLock(inner);
			case EUnary(op, inner): op != "*" && takesNoLock(inner);
			case ELitUnit | ELitInt(_) | ELitUInt32(_) | ELitFloat(_) | ELitBool(_) | ELitString(_): true;
			case EPath(path): !READ_LOCALS.contains(RustPathAnalysis.localIdentifierName(path));
			case EBinary(_, left, right): takesNoLock(left) && takesNoLock(right);
			// A copy of a local is a counter update or a copy of its bits.
			case ECall(EField(EPath(path), clone), []) if (RustPathAnalysis.matchesPlainMember(clone, "clone")): takesNoLock(EPath(path));
			case ECall(EPath(path), args): isPlainConstructor(path) && Lambda.foreach(args, takesNoLock);
			case EClosure([], body, _): body.stmts.length == 0 && body.tail != null && takesNoLock(body.tail);
			case EBlock({stmts: stmts, tail: tail}):
				tail != null && takesNoLock(tail) && Lambda.foreach(stmts, stmt -> switch (stmt) {
					case RLet(name, _, _, value): !READ_LOCALS.contains(name) && value != null && takesNoLock(value);
					case _: false;
				});
			case EIf(condition, yes, no): takesNoLock(condition) && takesNoLock(yes) && (no == null || takesNoLock(no));
			case EMatch(value, arms): takesNoLock(value) && Lambda.foreach(arms, (arm:RustMatchArm) -> takesNoLock(arm.expr));
			case _: false;
		};
	}

	/** Functions that only build a value, or throw. **/
	static function isPlainConstructor(path:reflaxe.rust.ast.RustAST.RustPath):Bool {
		return RustPathAnalysis.localIdentifierName(path) == "Some"
			|| RustPathAnalysis.matchesPlainRelative(path, ["hxrt", "exception", "throw"])
			|| RustPathAnalysis.matchesPlainRelative(path, ["hxrt", "exception", "null_access"])
			|| RustPathAnalysis.matchesPlainRelative(path, ["hxrt", "dynamic", "from"])
			|| RustPathAnalysis.matchesPlainRelative(path, ["hxrt", "string", "HxString", "from"])
			|| RustPathAnalysis.matchesPlainRelative(path, ["hxrt", "string", "HxString", "null"])
			|| RustPathAnalysis.matchesPlainRelative(path, ["String", "from"])
			|| RustPathAnalysis.matchesPlainCrate(path, ["hx_box", "HxNullValue", "hx_null"]);
	}
}
