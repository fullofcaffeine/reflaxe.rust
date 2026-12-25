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
	- The statement form moves the value: `{ let __tmp = f(); b.borrow_mut().name = __tmp; }`. `items[i] = text`
	  is the same with a call that stores the value.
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
				var inlined = after.length == 1 && !stmts[at].match(RLet(_, _, _ != null => true, _)) && takesNoLock(value);
				var stored = inlined ? [for (stmt in after) withValueInPlace(stmt, value)] : [null];
				var kept = if (stored.contains(null)) stmts.slice(0, at + 1).concat([for (stmt in after) withMovedValue(stmt)]); else
					stmts.slice(0, at).concat(stored);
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

	/** `place = value` for `place = __tmp`, or null for another shape. **/
	static function withValueInPlace(stmt:RustStmt, value:RustExpr):Null<RustStmt> {
		return switch (withMovedValue(stmt)) {
			case RSemi(EAssign(place, assigned)) if (uses([RSemi(assigned)]) == 1):
				var failed = false;
				function inPlace(expr:RustExpr):RustExpr
					return switch (expr) {
						case EOrigin(origin, inner): EOrigin(origin, inPlace(inner));
						case ECall(callee, [argument]) if (callee.match(EPath(_))): ECall(callee, [inPlace(argument)]);
						case _ if (isValue(expr)): value;
						case _:
							failed = true;
							expr;
					};
				var result = inPlace(assigned);
				failed ? null : RSemi(EAssign(place, result));
			case _: null;
		};
	}

	/** Moves the value where the statement copies it, unless that place runs more than once or later. **/
	static function withMovedValue(stmt:RustStmt):RustStmt {
		var once = true;
		RustPassTools.mapStmtDeep(stmt, inner -> {
			if (inner.match(RWhile(_, _) | RLoop(_) | RFor(_, _, _)) && uses([inner]) > 0)
				once = false;
			return inner;
		}, expr -> {
			switch (expr) {
				case EClosure(_, body, _) if (uses([RSemi(EBlock(body))]) > 0): once = false;
				case _:
			}
			return expr;
		});
		return !once ? stmt : RustPassTools.mapStmtDeep(stmt, inner -> inner, expr -> switch (expr) {
			case ECall(EField(receiver, member), []) if (isValue(receiver) && RustPathAnalysis.matchesPlainMember(member, "clone")): receiver;
			case _: expr;
		});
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
