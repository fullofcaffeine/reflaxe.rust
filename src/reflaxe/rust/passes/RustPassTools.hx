package reflaxe.rust.passes;

import reflaxe.rust.ast.RustAST;
import reflaxe.rust.ast.RustAST.RustAssociatedItem;
import reflaxe.rust.ast.RustAST.RustBlock;
import reflaxe.rust.ast.RustAST.RustExpr;
import reflaxe.rust.ast.RustAST.RustFile;
import reflaxe.rust.ast.RustAST.RustFunction;
import reflaxe.rust.ast.RustAST.RustItem;
import reflaxe.rust.ast.RustAST.RustMatchArm;
import reflaxe.rust.ast.RustAST.RustStmt;
import reflaxe.rust.ast.RustAST.RustStructLitField;

/**
	Shared traversal helpers for Rust AST passes.

	Why
	- Profile passes need consistent recursive traversal over the same tree shapes.
	- Re-implementing recursion in each pass is error-prone and makes behavior drift likely.

	What
	- Small mapper utilities that walk files/functions/blocks/expressions and let a pass inject
	  targeted rewrites.

	How
	- Passes provide a closure for statement and/or expression transformation.
	- Helpers preserve original structure and only replace visited nodes.
**/
class RustPassTools {
	public static function mapFile(file:RustFile, mapStmt:RustStmt->RustStmt, mapExpr:RustExpr->RustExpr):RustFile {
		return {
			items: [for (item in file.items) mapItem(item, mapStmt, mapExpr)]
		};
	}

	static function mapItem(item:RustItem, mapStmt:RustStmt->RustStmt, mapExpr:RustExpr->RustExpr):RustItem {
		return switch (item) {
			case ROrigin(origin, inner):
				ROrigin(origin, mapItem(inner, mapStmt, mapExpr));
			case RItemGroup(group):
				RItemGroup(group.withItems([for (child in group) mapItem(child, mapStmt, mapExpr)]));
			case RAttributed(value):
				RAttributed(value.withTarget(mapItem(value.target, mapStmt, mapExpr)));
			case RModule(declaration):
				if (!declaration.isInline)
					item;
				else
					RModule(declaration.withItems([for (child in declaration) mapItem(child, mapStmt, mapExpr)]));
			case RConst(declaration):
				RConst(declaration.withValue(mapExprDeep(declaration.value, mapExpr)));
			case RStatic(declaration):
				RStatic(declaration.withValue(mapExprDeep(declaration.value, mapExpr)));
			case RFn(f):
				RFn(mapFunction(f, mapStmt, mapExpr));
			case RTrait(declaration):
				RTrait(declaration.withItems([for (associated in declaration) mapAssociatedItem(associated, mapStmt, mapExpr)]));
			case RImpl(i):
				RImpl(i.withItems([for (associated in i) mapAssociatedItem(associated, mapStmt, mapExpr)]));
			case RInnerAttribute(_) | RComment(_) | RUse(_) | RTypeAlias(_) | RStruct(_) | REnum(_) | RRaw(_):
				item;
		}
	}

	static function mapAssociatedItem(item:RustAssociatedItem, mapStmt:RustStmt->RustStmt, mapExpr:RustExpr->RustExpr):RustAssociatedItem {
		return switch (item) {
			case AssocFunction(method):
				method.body == null ? item : AssocFunction(method.withBody(mapBlock(method.body, mapStmt, mapExpr)));
			case AssocConst(declaration):
				declaration.value == null ? item : AssocConst(declaration.withValue(mapExprDeep(declaration.value, mapExpr)));
			case AssocType(_) | AssocRaw(_):
				item;
		};
	}

	public static function mapFunction(f:RustFunction, mapStmt:RustStmt->RustStmt, mapExpr:RustExpr->RustExpr):RustFunction {
		return {
			name: f.name,
			isPub: f.isPub,
			vis: f.vis,
			isAsync: f.isAsync,
			generics: f.generics,
			args: f.args,
			ret: f.ret,
			body: mapBlock(f.body, mapStmt, mapExpr)
		};
	}

	public static function mapBlock(b:RustBlock, mapStmt:RustStmt->RustStmt, mapExpr:RustExpr->RustExpr):RustBlock {
		return {
			stmts: [for (s in b.stmts) mapStmtDeep(s, mapStmt, mapExpr)],
			tail: b.tail == null ? null : mapExprDeep(b.tail, mapExpr)
		};
	}

	public static function mapStmtDeep(s:RustStmt, mapStmt:RustStmt->RustStmt, mapExpr:RustExpr->RustExpr):RustStmt {
		switch (s) {
			case SOrigin(origin, inner):
				return SOrigin(origin, mapStmtDeep(inner, mapStmt, mapExpr));
			case _:
		}
		var deep:RustStmt = switch (s) {
			case SOrigin(_, _): throw "unreachable nested Rust statement origin";
			case RLet(name, mutable, ty, expr):
				RLet(name, mutable, ty, expr == null ? null : mapExprDeep(expr, mapExpr));
			case RSemi(e):
				RSemi(mapExprDeep(e, mapExpr));
			case RExpr(e, needsSemicolon):
				RExpr(mapExprDeep(e, mapExpr), needsSemicolon);
			case RReturn(e):
				RReturn(e == null ? null : mapExprDeep(e, mapExpr));
			case RWhile(cond, body):
				RWhile(mapExprDeep(cond, mapExpr), mapBlock(body, mapStmt, mapExpr));
			case RLoop(body):
				RLoop(mapBlock(body, mapStmt, mapExpr));
			case RFor(binding, iter, body):
				RFor(binding, mapExprDeep(iter, mapExpr), mapBlock(body, mapStmt, mapExpr));
			case RBreak:
				RBreak;
			case RContinue:
				RContinue;
		};
		return mapStmt(deep);
	}

	public static function mapExprDeep(e:RustExpr, mapExpr:RustExpr->RustExpr):RustExpr {
		switch (e) {
			case EOrigin(origin, inner):
				return EOrigin(origin, mapExprDeep(inner, mapExpr));
			case _:
		}
		var deep:RustExpr = switch (e) {
			case EOrigin(_, _): throw "unreachable nested Rust expression origin";
			case ERaw(_) | ESelf | ELitUnit | ELitInt(_) | ELitUInt32(_) | ELitFloat(_) | ELitBool(_) | ELitString(_) | EPath(_):
				e;
			case ECall(func, args):
				ECall(mapExprDeep(func, mapExpr), [for (arg in args) mapExprDeep(arg, mapExpr)]);
			case EMacroCall(name, args):
				EMacroCall(name, [for (arg in args) mapExprDeep(arg, mapExpr)]);
			case EClosure(args, body, isMove):
				EClosure(args, mapBlock(body, s -> s, mapExpr), isMove);
			case EBinary(op, left, right):
				EBinary(op, mapExprDeep(left, mapExpr), mapExprDeep(right, mapExpr));
			case EUnary(op, expr):
				EUnary(op, mapExprDeep(expr, mapExpr));
			case ERange(start, end):
				ERange(mapExprDeep(start, mapExpr), mapExprDeep(end, mapExpr));
			case ECast(expr, ty):
				ECast(mapExprDeep(expr, mapExpr), ty);
			case EIndex(recv, index):
				EIndex(mapExprDeep(recv, mapExpr), mapExprDeep(index, mapExpr));
			case EStructLit(path, fields):
				EStructLit(path, [for (field in fields) mapStructField(field, mapExpr)]);
			case EBlock(block):
				EBlock(mapBlock(block, s -> s, mapExpr));
			case EIf(cond, thenExpr, elseExpr):
				EIf(mapExprDeep(cond, mapExpr), mapExprDeep(thenExpr, mapExpr), elseExpr == null ? null : mapExprDeep(elseExpr, mapExpr));
			case EMatch(scrutinee, arms):
				EMatch(mapExprDeep(scrutinee, mapExpr), [for (arm in arms) mapMatchArm(arm, mapExpr)]);
			case EAssign(lhs, rhs):
				EAssign(mapExprDeep(lhs, mapExpr), mapExprDeep(rhs, mapExpr));
			case EField(recv, field):
				EField(mapExprDeep(recv, mapExpr), field);
			case EPinAsyncMove(body):
				EPinAsyncMove(mapBlock(body, s -> s, mapExpr));
			case EAwait(expr):
				EAwait(mapExprDeep(expr, mapExpr));
		};
		return mapExpr(deep);
	}

	static function mapStructField(field:RustStructLitField, mapExpr:RustExpr->RustExpr):RustStructLitField {
		return {
			name: field.name,
			expr: mapExprDeep(field.expr, mapExpr)
		};
	}

	static function mapMatchArm(arm:RustMatchArm, mapExpr:RustExpr->RustExpr):RustMatchArm {
		return {
			pat: arm.pat,
			expr: mapExprDeep(arm.expr, mapExpr)
		};
	}
}
