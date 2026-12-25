package reflaxe.rust.lower;

import reflaxe.rust.ast.RustAST.RustExpr;
import reflaxe.rust.ast.RustAST.RustPath;
import reflaxe.rust.ast.RustAST.RustStmt;
import reflaxe.rust.ast.RustPathAnalysis;
import reflaxe.rust.passes.RustPassTools;

/**
	Removes the value of an assignment that is only a statement.

	Why
	- In Haxe an assignment has a value: `a = b.name = text`. Its lowering therefore keeps a copy of the assigned
	  value: `{ let __tmp = text; b.borrow_mut().name = __tmp.clone(); __tmp }`. As a statement, nobody reads that
	  copy, and the clone is a counter update or a new text each time.

	What
	- The statement form moves the value: `{ let __tmp = f(); b.borrow_mut().name = __tmp; }`.
	- A value that takes no lock needs no name: `b.borrow_mut().name = text.clone()`.

	How
	- Rust evaluates the assigned value before the place. The name is still needed when the value may hold a read
	  guard, because a guard in the same statement would live until the write and block it.
	- Anything else, such as a value that is used twice, keeps its form.
**/
class DiscardedAssignment {
	static inline final VALUE = "__tmp";

	public static function statement(assignment:RustExpr):RustExpr {
		switch (assignment) {
			case EOrigin(origin, inner):
				return EOrigin(origin, statement(inner));
			case EBlock({stmts: stmts, tail: tail}) if (tail != null && isValue(tail)):
				var at = -1;
				for (index in 0...stmts.length)
					if (stmts[index].match(RLet(VALUE, false, _, _)))
						at = index;
				if (at < 0 || at == stmts.length - 1)
					return assignment;
				var value = switch (stmts[at]) {
					case RLet(_, _, _, expr): expr;
					case _: null;
				};
				var after = stmts.slice(at + 1);
				if (value == null || uses(after) != 1)
					return assignment;
				// The one use must run once, directly in the statement, for the value to move there.
				var inlined = after.length == 1 && !stmts[at].match(RLet(_, _, _ != null => true, _)) && takesNoLock(value);
				var rewritten = [for (stmt in after) replaceUse(stmt, inlined ? value : null)];
				if (rewritten.contains(null))
					return EBlock({stmts: stmts, tail: null});
				var kept = stmts.slice(0, inlined ? at : at + 1).concat(rewritten);
				return switch (kept) {
					case [RSemi(only)]: only;
					case _: EBlock({stmts: kept, tail: null});
				}
			case _:
				return assignment;
		}
	}

	static function isValue(expr:RustExpr):Bool
		return switch (expr) {
			case EOrigin(_, inner): isValue(inner);
			case EPath(path): RustPathAnalysis.localIdentifierName(path) == VALUE;
			case _: false;
		};

	static function uses(stmts:Array<RustStmt>):Int {
		var count = 0;
		for (stmt in stmts)
			RustPassTools.mapStmtDeep(stmt, stmt -> stmt, expr -> {
				if (!expr.match(EOrigin(_, _)) && isValue(expr))
					count++;
				return expr;
			});
		return count;
	}

	/** `place = __tmp.clone()` or `place = __tmp` with the value moved in, or null for another shape. **/
	static function replaceUse(stmt:RustStmt, inlined:Null<RustExpr>):Null<RustStmt> {
		return switch (stmt) {
			case RSemi(EAssign(place, assigned)) if (uses([RSemi(assigned)]) == 1):
				var failed = false;
				function moved(expr:RustExpr):RustExpr
					return switch (expr) {
						case EOrigin(origin, inner): EOrigin(origin, moved(inner));
						case ECall(EField(receiver, member), []) if (isValue(receiver) && RustPathAnalysis.matchesPlainMember(member, "clone")):
							inlined ?? receiver;
						case ECall(callee, [argument]) if (callee.match(EPath(_))): ECall(callee, [moved(argument)]);
						case _ if (isValue(expr)): inlined ?? expr;
						case _:
							failed = true;
							expr;
					};
				var result = moved(assigned);
				failed ? null : RSemi(EAssign(place, result));
			case _ if (uses([stmt]) == 0): stmt;
			case _: null;
		};
	}

	/** Locals, constants, copies of locals, and function calls that get only these. A call returns no guard. **/
	static function takesNoLock(expr:RustExpr):Bool
		return switch (expr) {
			case EOrigin(_, inner): takesNoLock(inner);
			case ELitInt(_) | ELitUInt32(_) | ELitFloat(_) | ELitBool(_) | ELitString(_) | EPath(_): true;
			case ECall(EField(receiver, member), []): receiver.match(EPath(_)) && (RustPathAnalysis.matchesPlainMember(member, "clone")
				|| RustPathAnalysis.matchesPlainMember(member, "get_value"));
			case ECall(EPath(_), arguments) | EMacroCall("format", arguments): Lambda.foreach(arguments, takesNoLock);
			case EUnary("-" | "!" | "&", inner): takesNoLock(inner);
			case EBinary(_, left, right): takesNoLock(left) && takesNoLock(right);
			case _: false;
		};
}
