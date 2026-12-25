package reflaxe.rust.lower;

import reflaxe.rust.ast.RustAST.RustExpr;
import reflaxe.rust.ast.RustAST.RustIdentifier;
import reflaxe.rust.ast.RustAST.RustMember;
import reflaxe.rust.ast.RustAST.RustOriginTools;
import reflaxe.rust.ast.RustAST.RustPath;
import reflaxe.rust.ast.RustAST.RustPathSegment;
import reflaxe.rust.ast.RustAST.RustStmt;
import reflaxe.rust.ast.RustAST.RustType;

/**
	Operations on an array that its object stores directly as a Rust `Vec` (haxe_rust-bx11).

	Why
	- `PrivateArrayFieldAnalyzer` finds the fields. Their operations open the object once and work on its `Vec`,
	  like handwritten Rust.

	What
	- `{ let __b = self_.borrow(); __b.items.get(i as usize).copied() }`, and the same for the other operations.
	  Operations that change the array open the object with `borrow_mut`.

	How
	- `read` is the ordinary read of the field, `{ let __b = object.borrow(); __b.items.clone() }`. The object
	  part of it is reused, so receivers that need a local keep it.
	- The object must not be open while other code runs: a second lock on it could wait for ever. An argument
	  that could take a lock is therefore computed first and kept in a local.
**/
class DirectArrayField {
	/** The result of `operation`, with the type that the same method of `hxrt::array::Array` gives. **/
	public static function call(read:RustExpr, operation:String, args:Array<RustExpr>, copied:Bool):RustExpr {
		var before:Array<RustStmt> = [];
		var given = [
			for (index => argument in args)
				if (BorrowedArrayField.takesNoLock(argument)) argument else {
					before.push(RLet("__hx_a" + index, false, null, argument));
					local("__hx_a" + index);
				}
		];
		return switch (operation) {
			case "len": opened(read, before, false, items -> method(items, "len", []));
			case "get": opened(read, before, false, items -> method(method(items, "get", given), copied ? "copied" : "cloned", []));
			case "pop" | "reverse": opened(read, before, true, items -> method(items, operation, []));
			case "unshift": opened(read, before, true, items -> method(items, "insert", [ELitInt(0), given[0]]));
			case "shift":
				opened(read, before, true, items -> EIf(method(items, "is_empty", []), local("None"),
					ECall(local("Some"), [method(items, "remove", [ELitInt(0)])])));
			case "push":
				opened(read, before, true, items -> EBlock({
					stmts: [RSemi(method(items, "push", given))],
					tail: ECast(method(items, "len", []), RI32)
				}));
			case "set_haxe":
				opened(read, before, true, items -> ECall(EPath(RustPath.relative([for (name in ["hxrt", "array", "store"]) RustPathSegment.plain(name)])),
					[EUnary("&mut ", items)].concat(given)));
			case _: throw 'internal compiler error: array operation `$operation` has no direct form';
		};
	}

	/** `push` without the new length, for a statement. Other expressions stay as they are. **/
	public static function withoutLength(expression:RustExpr):RustExpr {
		return switch (expression) {
			case EOrigin(origin, inner): EOrigin(origin, withoutLength(inner));
			case EBlock({stmts: stmts, tail: EBlock({stmts: [push], tail: ECast(_, _)})}): EBlock({stmts: stmts.concat([push]), tail: null});
			case _: expression;
		};
	}

	static function opened(read:RustExpr, before:Array<RustStmt>, writes:Bool, operation:RustExpr->RustExpr):RustExpr {
		switch (RustOriginTools.withoutExpressionOrigin(read)) {
			case EBlock({stmts: stmts, tail: tail}) if (tail != null && stmts.length > 0):
				switch [stmts[stmts.length - 1], RustOriginTools.withoutExpressionOrigin(tail)] {
					case [RLet("__b", false, null, ECall(EField(object, _), [])), ECall(EField(items, _), [])]:
						var guard = RLet("__b", writes, null, ECall(EField(object, RustMember.plain(writes ? "borrow_mut" : "borrow")), []));
						return EBlock({stmts: stmts.slice(0, stmts.length - 1).concat(before).concat([guard]), tail: operation(items)});
					case _:
				}
			case _:
		}
		throw "internal compiler error: unexpected form of a directly stored array field";
	}

	static function method(receiver:RustExpr, name:String, args:Array<RustExpr>):RustExpr
		return ECall(EField(receiver, RustMember.plain(name)), args);

	static function local(name:String):RustExpr
		return EPath(RustPath.single(name));
}
