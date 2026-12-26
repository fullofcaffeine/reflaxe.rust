package reflaxe.rust.passes;

import reflaxe.rust.CompilationContext;
import reflaxe.rust.ast.RustAST.RustAssociatedItem;
import reflaxe.rust.ast.RustAST.RustBlock;
import reflaxe.rust.ast.RustAST.RustExpr;
import reflaxe.rust.ast.RustAST.RustFile;
import reflaxe.rust.ast.RustAST.RustFunction;
import reflaxe.rust.ast.RustAST.RustItem;
import reflaxe.rust.ast.RustAST.RustMatchArm;
import reflaxe.rust.ast.RustAST.RustOriginTools;
import reflaxe.rust.ast.RustAST.RustStmt;
import reflaxe.rust.ast.RustAST.RustStructLitField;
import reflaxe.rust.ast.RustAST.RustType;
import reflaxe.rust.ast.RustPathAnalysis;

/**
	StatementCleanupPass

	Why
	- Some typed lowering paths are semantically correct but still produce Rust warning-shapes such as
	  `let mut x; x = value;`, dead discarded path statements (`x;`), and initialized temporaries that
	  are never referenced again.
	- Those artifacts are especially harmful in `#![deny(warnings)]` fixtures because they obscure real
	  regressions behind compiler-generated noise.

	What
	- Performs conservative block-local cleanup after expression lowering.
	- Rewrites four patterns:
	  1) `let x; x = rhs;` -> `let x = rhs;` (keeping `mut` only when later writes still need it)
	  2) `let tmp = rhs;` where ordinary `tmp` is never mentioned again -> `let _ = rhs;`
	  3) pure discarded statements like `x;` or `123;` -> removed
	  4) `if condition { } else { work }` -> `if !condition { work }`

	How
	- Recursively rewrites nested blocks/expressions first, including trait defaults and associated
	  constant initializers, then applies block-local cleanup to the rewritten statement list.
	- Name-usage checks treat `ERaw` as a typed blind spot and conservatively scan its text for
	  identifier references, because some std/native fallback boundaries still emit raw Rust that can
	  mention local bindings.
	- Closure parameters and match-arm patterns are inspected structurally, so a same-named inner
	  binding shadows rather than falsely retaining an unused outer local.
	- The pass stays intentionally conservative: it only collapses direct local assignments and only
	  removes discarded expressions when they are side-effect-free.
	- A named binding beginning with `_` is an intentional Rust lifetime boundary, not an unused-value
	  warning shape. It is retained because changing `_guard` to `_` drops an RAII guard immediately.
**/
class StatementCleanupPass implements RustPass {
	public function new() {}

	public function name():String {
		return "statement_cleanup";
	}

	public function run(file:RustFile, _context:CompilationContext):RustFile {
		return {
			items: [for (item in file.items) rewriteItem(item)]
		};
	}

	function rewriteItem(item:RustItem):RustItem {
		return switch (item) {
			case ROrigin(origin, inner): ROrigin(origin, rewriteItem(inner));
			case RItemGroup(group): RItemGroup(group.withItems([for (child in group) rewriteItem(child)]));
			case RAttributed(value):
				RAttributed(value.withTarget(rewriteItem(value.target)));
			case RModule(declaration):
				if (!declaration.isInline)
					item;
				else
					RModule(declaration.withItems([for (child in declaration) rewriteItem(child)]));
			case RFn(f):
				RFn(rewriteFunction(f));
			case RTrait(declaration):
				RTrait(declaration.withItems([for (associated in declaration) rewriteAssociatedItem(associated)]));
			case RImpl(i):
				RImpl(i.withItems([for (associated in i) rewriteAssociatedItem(associated)]));
			case RInnerAttribute(_) | RComment(_) | RUse(_) | RConst(_) | RStatic(_) | RTypeAlias(_) | RStruct(_) | REnum(_) | RRaw(_):
				item;
		};
	}

	function rewriteAssociatedItem(item:RustAssociatedItem):RustAssociatedItem {
		return switch (item) {
			case AssocFunction(method):
				method.body == null ? item : AssocFunction(method.withBody(rewriteBlock(method.body)));
			case AssocConst(declaration):
				declaration.value == null ? item : AssocConst(declaration.withValue(rewriteExpr(declaration.value)));
			case AssocType(_) | AssocRaw(_): item;
		};
	}

	function rewriteFunction(f:RustFunction):RustFunction {
		return {
			name: f.name,
			isPub: f.isPub,
			vis: f.vis,
			isAsync: f.isAsync,
			generics: f.generics,
			args: f.args,
			ret: f.ret,
			body: rewriteBlock(f.body)
		};
	}

	function rewriteBlock(block:RustBlock):RustBlock {
		var stmts = [for (stmt in block.stmts) rewriteStmt(stmt)];
		var tail = block.tail == null ? null : rewriteExpr(block.tail);
		return cleanupBlock(stmts, tail);
	}

	/** `HxString::from(value);` as a statement converts text that nobody reads, and Rust warns about that. **/
	function withoutUnusedTextConversion(expr:RustExpr):RustExpr {
		return switch (RustOriginTools.withoutExpressionOrigin(expr)) {
			case ECall(callee, [value]):
				switch (RustOriginTools.withoutExpressionOrigin(callee)) {
					case EPath(path) if (RustPathAnalysis.matchesPlainRelative(path, ["hxrt", "string", "HxString", "from"])):
						RustOriginTools.replaceExpressionPreservingOrigins(expr, value);
					case _: expr;
				}
			case _: expr;
		};
	}

	function rewriteStmt(stmt:RustStmt):RustStmt {
		return switch (stmt) {
			case SOrigin(origin, inner): SOrigin(origin, rewriteStmt(inner));
			case RLet(name, mutable, ty, expr):
				RLet(name, mutable, ty, expr == null ? null : rewriteExpr(expr));
			case RSemi(expr):
				RSemi(rewriteExpr(withoutUnusedTextConversion(expr)));
			case RExpr(expr, needsSemicolon):
				RExpr(rewriteExpr(expr), needsSemicolon);
			case RReturn(expr):
				RReturn(expr == null ? null : rewriteExpr(expr));
			case RWhile(cond, body):
				RWhile(rewriteExpr(cond), rewriteBlock(body));
			case RLoop(body):
				RLoop(rewriteBlock(body));
			case RFor(binding, iter, body):
				RFor(binding, rewriteExpr(iter), rewriteBlock(body));
			case RBreak | RContinue:
				stmt;
		};
	}

	function rewriteExpr(expr:RustExpr):RustExpr {
		return switch (expr) {
			case EOrigin(origin, inner): EOrigin(origin, rewriteExpr(inner));
			case ERaw(_) | ESelf | ELitUnit | ELitInt(_) | ELitUInt32(_) | ELitFloat(_) | ELitBool(_) | ELitString(_) | EPath(_):
				expr;
			case ECall(func, args):
				ECall(rewriteExpr(func), [for (arg in args) rewriteExpr(arg)]);
			case EMacroCall(name, args):
				EMacroCall(name, [for (arg in args) rewriteExpr(arg)]);
			case EClosure(args, body, isMove):
				EClosure(args, rewriteBlock(body), isMove);
			case EBinary(op, left, right):
				EBinary(op, rewriteExpr(left), rewriteExpr(right));
			case EUnary(op, inner):
				EUnary(op, rewriteExpr(inner));
			case ERange(start, end):
				ERange(rewriteExpr(start), rewriteExpr(end));
			case ECast(inner, ty):
				ECast(rewriteExpr(inner), ty);
			case EIndex(recv, index):
				EIndex(rewriteExpr(recv), rewriteExpr(index));
			case EStructLit(path, fields):
				EStructLit(path, [for (field in fields) rewriteStructLitField(field)]);
			case EBlock(block):
				EBlock(rewriteBlock(block));
			case EIf(cond, thenExpr, elseExpr):
				var rewrittenCondition = rewriteExpr(cond);
				var rewrittenThen = rewriteExpr(thenExpr);
				var rewrittenElse = elseExpr == null ? null : rewriteExpr(elseExpr);
				if (rewrittenElse != null && isEmptyUnitBlock(rewrittenThen) && !isEmptyUnitBlock(rewrittenElse))
					EIf(negateCondition(rewrittenCondition), rewrittenElse, null);
				else
					EIf(rewrittenCondition, rewrittenThen, rewrittenElse);
			case EMatch(scrutinee, arms):
				EMatch(rewriteExpr(scrutinee), [for (arm in arms) rewriteMatchArm(arm)]);
			case EAssign(lhs, rhs):
				EAssign(rewriteExpr(lhs), rewriteExpr(rhs));
			case EField(recv, field):
				EField(rewriteExpr(recv), field);
			case EPinAsyncMove(body):
				EPinAsyncMove(rewriteBlock(body));
			case EAwait(inner):
				EAwait(rewriteExpr(inner));
		};
	}

	/**
		Recognizes the exact no-work branch that can be removed without changing its value.

		Why / What / How
		- Haxe can type a guarded switch arm as an `if` whose successful branch is an empty unit block.
		- Only a structural block with no statements and no tail qualifies; calls, raw code, nested blocks,
		  and other expressions are never guessed to be empty.
		- Origin wrappers are transparent for inspection and remain attached when the enclosing `if` is rebuilt.
	**/
	function isEmptyUnitBlock(expression:RustExpr):Bool {
		return switch (RustOriginTools.withoutExpressionOrigin(expression)) {
			case EBlock(block): block.stmts.length == 0 && block.tail == null;
			case _: false;
		};
	}

	/**
		Builds the structural complement of a Rust boolean condition.

		Why / What / How
		- Moving an `else` body into the `then` branch requires the opposite condition while preserving
		  exactly one evaluation and the original left-to-right operand order.
		- Equality complements keep common generated code readable; an existing `!` is removed,
		  and every other condition receives one structural unary `!` node for the printer to parenthesize.
		  Ordering comparisons deliberately keep `!`: `<` and `>=` are not complements for floating-point NaN.
		- The complete origin chain on the original condition is copied onto the replacement expression.
	**/
	function negateCondition(condition:RustExpr):RustExpr {
		var replacement = switch (RustOriginTools.withoutExpressionOrigin(condition)) {
			case EUnary("!", inner): inner;
			case EBinary("==", left, right): EBinary("!=", left, right);
			case EBinary("!=", left, right): EBinary("==", left, right);
			case core: EUnary("!", core);
		};
		return RustOriginTools.replaceExpressionPreservingOrigins(condition, replacement);
	}

	function rewriteStructLitField(field:RustStructLitField):RustStructLitField {
		return {
			name: field.name,
			expr: rewriteExpr(field.expr)
		};
	}

	function rewriteMatchArm(arm:RustMatchArm):RustMatchArm {
		return {
			pat: arm.pat,
			expr: rewriteExpr(arm.expr)
		};
	}

	function cleanupBlock(stmts:Array<RustStmt>, tail:Null<RustExpr>):RustBlock {
		var out:Array<RustStmt> = [];
		var pendingDecls:Array<{name:String, ty:Null<RustType>, template:RustStmt}> = [];

		function findPendingDecl(name:String):Null<{name:String, ty:Null<RustType>, template:RustStmt}> {
			for (decl in pendingDecls) {
				if (decl.name == name)
					return decl;
			}
			return null;
		}

		function flushPendingMentionedBy(stmt:RustStmt):Void {
			if (pendingDecls.length == 0)
				return;
			var remaining:Array<{name:String, ty:Null<RustType>, template:RustStmt}> = [];
			for (decl in pendingDecls) {
				if (stmtMentionsName(stmt, decl.name)) {
					out.push(RustOriginTools.replaceStatementPreservingOrigins(decl.template, RLet(decl.name, false, decl.ty, null)));
				} else {
					remaining.push(decl);
				}
			}
			pendingDecls = remaining;
		}

		function flushAllPending():Void {
			if (pendingDecls.length == 0)
				return;
			for (decl in pendingDecls)
				out.push(RustOriginTools.replaceStatementPreservingOrigins(decl.template, RLet(decl.name, false, decl.ty, null)));
			pendingDecls = [];
		}

		function flushPendingShadowedBy(name:String):Void {
			var pending = findPendingDecl(name);
			if (pending == null)
				return;
			pendingDecls = [for (decl in pendingDecls) if (decl.name != name) decl];
			out.push(RustOriginTools.replaceStatementPreservingOrigins(pending.template, RLet(pending.name, false, pending.ty, null)));
		}

		var i = 0;
		while (i < stmts.length) {
			var stmt = stmts[i];
			switch (RustOriginTools.withoutStatementOrigin(stmt)) {
				case RLet(name, _, ty, null):
					flushPendingShadowedBy(name);
					pendingDecls.push({name: name, ty: ty, template: stmt});
					i++;
					continue;
				case RLet(name, _, _, _):
					// A same-block declaration starts a new lexical binding after its initializer. Emit any
					// pending outer declaration before this statement so later assignments cannot attach to
					// the wrong binding or reorder the shadow relationship.
					flushPendingShadowedBy(name);
				case _:
			}

			var collapsed:Null<RustStmt> = null;
			switch (RustOriginTools.withoutStatementOrigin(stmt)) {
				case RSemi(expr) | RExpr(expr, true):
					switch (RustOriginTools.withoutExpressionOrigin(expr)) {
						case EAssign(lhs, rhs):
							switch (RustOriginTools.withoutExpressionOrigin(lhs)) {
								case EPath(path):
									var name = RustPathAnalysis.localIdentifierName(path);
									var pending = name == null ? null : findPendingDecl(name);
									if (name != null && pending != null) {
										pendingDecls = [for (decl in pendingDecls) if (decl.name != name) decl];
										var mutable = hasDirectAssignmentAfter(stmts, tail, i + 1, name, pending.ty);
										var initializer = transferAssignmentOrigins(stmt, expr, rhs);
										collapsed = RustOriginTools.replaceStatementPreservingOrigins(pending.template,
											RLet(name, mutable, pending.ty, initializer));
									}
								case _:
							}
						case EBlock(block):
							collapsed = collapsePendingBlockAssignment(stmt, expr, block, pendingDecls, stmts, tail, i);
						case _:
					}
				case _:
			}

			if (collapsed != null) {
				switch (RustOriginTools.withoutStatementOrigin(collapsed)) {
					case RLet(name, _, _, _):
						pendingDecls = [for (decl in pendingDecls) if (decl.name != name) decl];
					case _:
				}
				if (!isDeadDiscardStmt(collapsed))
					out.push(rewriteUnusedBindingIfNeeded(collapsed, stmts, tail, i + 1));
				i++;
				continue;
			}

			flushPendingMentionedBy(stmt);

			if (!isDeadDiscardStmt(stmt))
				out.push(rewriteUnusedBindingIfNeeded(stmt, stmts, tail, i + 1));
			i++;
		}
		flushAllPending();
		return {stmts: out, tail: tail};
	}

	function collapsePendingBlockAssignment(containerStatement:RustStmt, containerExpression:RustExpr, block:RustBlock,
			pendingDecls:Array<{name:String, ty:Null<RustType>, template:RustStmt}>, stmts:Array<RustStmt>, tail:Null<RustExpr>,
			currentIndex:Int):Null<RustStmt> {
		if (block.stmts.length == 0)
			return null;
		if (block.tail != null) {
			for (decl in pendingDecls) {
				if (exprMentionsName(block.tail, decl.name))
					return null;
			}
		}

		var lastStmt = block.stmts[block.stmts.length - 1];
		var assignment:Null<{name:String, rhs:RustExpr, statement:RustStmt, expression:RustExpr}> = null;
		switch (RustOriginTools.withoutStatementOrigin(lastStmt)) {
			case RSemi(expr) | RExpr(expr, true):
				switch (RustOriginTools.withoutExpressionOrigin(expr)) {
					case EAssign(lhs, rhs):
						switch (RustOriginTools.withoutExpressionOrigin(lhs)) {
						case EPath(path):
							var name = RustPathAnalysis.localIdentifierName(path);
							if (name != null)
								assignment = {name: name, rhs: rhs, statement: lastStmt, expression: expr};
							case _:
						}
					case _:
				}
			case _:
		}
		if (assignment == null)
			return null;

		var pending = null;
		for (decl in pendingDecls) {
			if (decl.name == assignment.name) {
				pending = decl;
				break;
			}
		}
		if (pending == null)
			return null;

		for (j in 0...block.stmts.length - 1) {
			var stmt = block.stmts[j];
			switch (RustOriginTools.withoutStatementOrigin(stmt)) {
				case RLet(bindName, _, _, initializer):
					if (initializer != null && exprMentionsName(initializer, assignment.name))
						return null;
					if (bindName == assignment.name)
						return null;
				case _:
					if (stmtMentionsName(stmt, assignment.name))
						return null;
			}
		}

		var mutable = hasDirectAssignmentAfter(stmts, tail, currentIndex + 1, assignment.name, pending.ty);
		var assignmentTail = transferAssignmentOrigins(assignment.statement, assignment.expression, assignment.rhs);
		var initCore = if (block.stmts.length == 1 && block.tail == null) {
			assignmentTail;
		} else {
			EBlock({
				stmts: block.stmts.slice(0, block.stmts.length - 1),
				tail: assignmentTail
			});
		};
		var initExpr = RustOriginTools.transferStatementOriginsToExpression(containerStatement,
			RustOriginTools.replaceExpressionPreservingOrigins(containerExpression, initCore));
		return RustOriginTools.replaceStatementPreservingOrigins(pending.template,
			RLet(assignment.name, mutable, pending.ty, initExpr));
	}

	/**
		Transfers the provenance of a removed assignment shell to its surviving initializer bytes.

		Why / What / How
		- Declaration folding deletes both the assignment statement and `EAssign` expression nodes.
		- Rebuild the assignment expression's origin chain around `rhs`, then convert the surrounding
		  statement chain to expression origins. Existing RHS origins remain deepest and therefore win
		  deterministic lookup ties.
	**/
	function transferAssignmentOrigins(statement:RustStmt, expression:RustExpr, rhs:RustExpr):RustExpr {
		return RustOriginTools.transferStatementOriginsToExpression(statement,
			RustOriginTools.replaceExpressionPreservingOrigins(expression, rhs));
	}

	/**
		Whether a folded declaration must be `let mut`: a later statement assigns the local, writes through
		it (`value.field = x`, `value[i] = x`), or borrows it mutably (`&mut value`). A write through a
		binding whose declared type is already a reference (`&mut T`) needs no `mut` on the binding.
	**/
	function hasDirectAssignmentAfter(stmts:Array<RustStmt>, tail:Null<RustExpr>, startIndex:Int, name:String, ?declaredType:RustType):Bool {
		var previous = placeWritesNeedMut;
		placeWritesNeedMut = declaredType == null || !declaredType.match(RBorrow(_, _, _));
		var result = statementsHaveDirectAssignmentToName(stmts, tail, startIndex, name);
		placeWritesNeedMut = previous;
		return result;
	}

	/** While scanning a folded declaration: whether writes through the local's places count as needing `mut`. **/
	var placeWritesNeedMut = true;

	/** The local a place expression (`value`, `value.field`, `value[i].field`) is rooted at, or null. **/
	function placeRootName(expr:RustExpr):Null<String> {
		return switch (RustOriginTools.withoutExpressionOrigin(expr)) {
			case EPath(path): RustPathAnalysis.localIdentifierName(path);
			case EField(receiver, _) | EIndex(receiver, _): placeWritesNeedMut ? placeRootName(receiver) : null;
			case _: null;
		};
	}

	/**
		Scans one lexical block for assignments to an already-declared outer local.

		Why
		- A nested `let value = initializer` does not shadow the outer `value` inside its initializer,
		  but it does shadow that spelling in every following sibling statement and in the block tail.
		- Treating a block as an unordered collection lets writes to the inner binding make the outer
		  collapsed declaration spuriously mutable, which becomes an `unused_mut` error under the
		  generated crate's warning policy.

		What
		- Visits statements in Rust evaluation order, admitting initializer evidence before applying the
		  new binding as a scope boundary.
		- Stops the scan when a same-named `let` enters scope; nested blocks perform the same analysis
		  independently and therefore cannot hide the outer binding after their own scope ends.

		How
		- `startIndex` supports the existing post-collapse scan without slicing or copying the statement
		  array.
		- Non-`let` statements delegate to the structural expression/statement traversal below.
	**/
	function statementsHaveDirectAssignmentToName(stmts:Array<RustStmt>, tail:Null<RustExpr>, startIndex:Int, name:String):Bool {
		for (i in startIndex...stmts.length) {
			switch (RustOriginTools.withoutStatementOrigin(stmts[i])) {
				case RLet(bindName, _, _, initializer):
					if (initializer != null && exprHasDirectAssignmentToName(initializer, name))
						return true;
					if (bindName == name)
						return false;
				case stmt:
					if (stmtHasDirectAssignmentToName(stmt, name))
						return true;
			}
		}
		return tail != null && exprHasDirectAssignmentToName(tail, name);
	}

	function stmtHasDirectAssignmentToName(stmt:RustStmt, name:String):Bool {
		return switch (stmt) {
			case SOrigin(_, inner): stmtHasDirectAssignmentToName(inner, name);
			case RLet(_, _, _, expr): expr != null && exprHasDirectAssignmentToName(expr, name);
			case RSemi(expr) | RExpr(expr, _) | RReturn(expr): expr != null && exprHasDirectAssignmentToName(expr, name);
			case RWhile(cond, body): exprHasDirectAssignmentToName(cond, name) || blockHasDirectAssignmentToName(body, name);
			case RLoop(body):
				blockHasDirectAssignmentToName(body, name);
			case RFor(binding, iter, body):
				exprHasDirectAssignmentToName(iter, name) || (!RustPathAnalysis.patternBindsName(binding, name) && blockHasDirectAssignmentToName(body, name));
			case RBreak | RContinue:
				false;
		};
	}

	function blockHasDirectAssignmentToName(block:RustBlock, name:String):Bool {
		return statementsHaveDirectAssignmentToName(block.stmts, block.tail, 0, name);
	}

	function exprHasDirectAssignmentToName(expr:RustExpr, name:String):Bool {
		return switch (expr) {
			case EOrigin(_, inner): exprHasDirectAssignmentToName(inner, name);
			case EAssign(lhs, rhs):
				// Assigning the local or writing through one of its places (`value.field = x`, haxe_rust-pfb4).
				var directlyAssigned = placeRootName(lhs) == name;
				directlyAssigned || exprHasDirectAssignmentToName(lhs, name) || exprHasDirectAssignmentToName(rhs, name);
			case EUnary("&mut ", inner) if (placeWritesNeedMut && placeRootName(inner) == name):
				true;
			case ECall(func, args): exprHasDirectAssignmentToName(func, name) || anyExprHasDirectAssignmentToName(args, name);
			case EMacroCall(_, args):
				anyExprHasDirectAssignmentToName(args, name);
			case EClosure(parameters, body, _):
				!RustPathAnalysis.closureParametersBindName(parameters, name) && blockHasDirectAssignmentToName(body, name);
			case EBinary(_, left, right): exprHasDirectAssignmentToName(left, name) || exprHasDirectAssignmentToName(right, name);
			case EUnary(_, inner) | ECast(inner, _) | EAwait(inner):
				exprHasDirectAssignmentToName(inner, name);
			case ERange(start, end): exprHasDirectAssignmentToName(start, name) || exprHasDirectAssignmentToName(end, name);
			case EIndex(recv, index): exprHasDirectAssignmentToName(recv, name) || exprHasDirectAssignmentToName(index, name);
			case EStructLit(_, fields):
				anyFieldHasDirectAssignmentToName(fields, name);
			case EBlock(block):
				blockHasDirectAssignmentToName(block, name);
			case EIf(cond, thenExpr, elseExpr): exprHasDirectAssignmentToName(cond,
					name) || exprHasDirectAssignmentToName(thenExpr, name) || (elseExpr != null
					&& exprHasDirectAssignmentToName(elseExpr, name));
			case EMatch(scrutinee, arms): exprHasDirectAssignmentToName(scrutinee, name) || anyArmHasDirectAssignmentToName(arms, name);
			case EField(recv, _):
				exprHasDirectAssignmentToName(recv, name);
			case EPinAsyncMove(body):
				blockHasDirectAssignmentToName(body, name);
			case ERaw(_) | ESelf | ELitUnit | ELitInt(_) | ELitUInt32(_) | ELitFloat(_) | ELitBool(_) | ELitString(_) | EPath(_):
				false;
		};
	}

	/**
		Replaces one genuinely unused ordinary binding with Rust's discard pattern.

		Why / What / How
		- `let value = effect();` warns when `value` is never read, so ordinary unused compiler bindings
		  become `let _ = effect();` while preserving evaluation.
		- Leading-underscore bindings are deliberately excluded: Rust treats `_guard` as a named value
		  whose destructor runs at scope exit, whereas `_` drops the value at the declaration.
		- Name-use analysis remains lexical; this final guard protects lifecycle intent independently of
		  whether a later expression reads the binding.
	**/
	function rewriteUnusedBindingIfNeeded(stmt:RustStmt, remainingStmts:Array<RustStmt>, tail:Null<RustExpr>, nextIndex:Int):RustStmt {
		return switch (stmt) {
			case SOrigin(origin, inner):
				SOrigin(origin, rewriteUnusedBindingIfNeeded(inner, remainingStmts, tail, nextIndex));
			case RLet(name, _, ty, expr)
				if (!StringTools.startsWith(name, "_")
					&& expr != null
					&& !blockMentionsNameAfter(remainingStmts, tail, nextIndex, name)):
				RLet("_", false, ty, expr);
			case _:
				stmt;
		};
	}

	function blockMentionsNameAfter(stmts:Array<RustStmt>, tail:Null<RustExpr>, startIndex:Int, name:String):Bool {
		return statementsMentionName(stmts, tail, startIndex, name);
	}

	/**
		Scans one lexical block for uses of an outer local without mistaking shadow binders for uses.

		Why
		- Binding a nested `value` is not itself a read of an outer `value`; only the new binding's
		  initializer can still refer to the outer local.
		- False uses prevent unused compiler temporaries from becoming `let _ = ...`, leaving generated
		  crates with warning-producing names even though the nested scope uses a different binding.

		What
		- Mirrors `statementsHaveDirectAssignmentToName`: initializer first, then a same-named `let`
		  terminates the scan for the rest of that lexical block.

		How
		- Nested expressions delegate back through `exprMentionsName`; a nested block owns its own stop
		  boundary, while scanning resumes normally after that block in the enclosing scope.
	**/
	function statementsMentionName(stmts:Array<RustStmt>, tail:Null<RustExpr>, startIndex:Int, name:String):Bool {
		for (i in startIndex...stmts.length) {
			switch (RustOriginTools.withoutStatementOrigin(stmts[i])) {
				case RLet(bindName, _, _, initializer):
					if (initializer != null && exprMentionsName(initializer, name))
						return true;
					if (bindName == name)
						return false;
				case stmt:
					if (stmtMentionsName(stmt, name))
						return true;
			}
		}
		return tail != null && exprMentionsName(tail, name);
	}

	function stmtMentionsName(stmt:RustStmt, name:String):Bool {
		return switch (stmt) {
			case SOrigin(_, inner): stmtMentionsName(inner, name);
			case RLet(_, _, _, expr): expr != null && exprMentionsName(expr, name);
			case RSemi(expr) | RExpr(expr, _) | RReturn(expr): expr != null && exprMentionsName(expr, name);
			case RWhile(cond, body): exprMentionsName(cond, name) || blockMentionsNameInBlock(body, name);
			case RLoop(body):
				blockMentionsNameInBlock(body, name);
			case RFor(binding, iter, body):
				exprMentionsName(iter, name) || (!RustPathAnalysis.patternBindsName(binding, name) && blockMentionsNameInBlock(body, name));
			case RBreak | RContinue:
				false;
		};
	}

	function blockMentionsNameInBlock(block:RustBlock, name:String):Bool {
		return blockMentionsNameAfter(block.stmts, block.tail, 0, name);
	}

	function exprMentionsName(expr:RustExpr, name:String):Bool {
		return switch (expr) {
			case EOrigin(_, inner): exprMentionsName(inner, name);
			case EPath(path):
				RustPathAnalysis.localIdentifierName(path) == name;
			case ECall(func, args): exprMentionsName(func, name) || anyExprMentionsName(args, name);
			case EMacroCall(_, args):
				anyExprMentionsName(args, name);
			case EClosure(parameters, body, _):
				!RustPathAnalysis.closureParametersBindName(parameters, name) && blockMentionsNameInBlock(body, name);
			case EBinary(_, left, right): exprMentionsName(left, name) || exprMentionsName(right, name);
			case EUnary(_, inner) | ECast(inner, _) | EAwait(inner):
				exprMentionsName(inner, name);
			case ERange(start, end): exprMentionsName(start, name) || exprMentionsName(end, name);
			case EIndex(recv, index): exprMentionsName(recv, name) || exprMentionsName(index, name);
			case EStructLit(_, fields):
				anyFieldMentionsName(fields, name);
			case EBlock(block):
				blockMentionsNameInBlock(block, name);
			case EIf(cond, thenExpr, elseExpr): exprMentionsName(cond,
					name) || exprMentionsName(thenExpr, name) || (elseExpr != null && exprMentionsName(elseExpr, name));
			case EMatch(scrutinee, arms): exprMentionsName(scrutinee, name) || anyArmMentionsName(arms, name);
			case EAssign(lhs, rhs): exprMentionsName(lhs, name) || exprMentionsName(rhs, name);
			case EField(recv, _):
				exprMentionsName(recv, name);
			case EPinAsyncMove(body):
				blockMentionsNameInBlock(body, name);
			case ERaw(raw):
				rawMentionsName(raw.code, name);
			case ESelf | ELitUnit | ELitInt(_) | ELitUInt32(_) | ELitFloat(_) | ELitBool(_) | ELitString(_):
				false;
		};
	}

	function rawMentionsName(raw:String, name:String):Bool {
		if (raw == null || name == null || name.length == 0)
			return false;
		var start = 0;
		while (true) {
			var idx = raw.indexOf(name, start);
			if (idx == -1)
				return false;
			var beforeOk = idx == 0 || !isRustIdentChar(raw.charCodeAt(idx - 1));
			var end = idx + name.length;
			var afterOk = end >= raw.length || !isRustIdentChar(raw.charCodeAt(end));
			if (beforeOk && afterOk)
				return true;
			start = idx + 1;
		}
		return false;
	}

	function isRustIdentChar(code:Int):Bool {
		return (code >= "a".code && code <= "z".code)
			|| (code >= "A".code && code <= "Z".code)
			|| (code >= "0".code && code <= "9".code)
			|| code == "_".code;
	}

	function isDeadDiscardStmt(stmt:RustStmt):Bool {
		return switch (stmt) {
			case SOrigin(_, inner): isDeadDiscardStmt(inner);
			case RSemi(expr) | RExpr(expr, true):
				isPureExpr(expr);
			case RExpr(expr, false):
				switch (RustOriginTools.withoutExpressionOrigin(expr)) {
					case EBlock(block): block.stmts.length == 0 && block.tail == null;
					case _: false;
				}
			case _:
				false;
		};
	}

	function isPureExpr(expr:RustExpr):Bool {
		return switch (expr) {
			case EOrigin(_, inner): isPureExpr(inner);
			case ESelf | EPath(_) | ELitUnit | ELitInt(_) | ELitUInt32(_) | ELitFloat(_) | ELitBool(_) | ELitString(_):
				true;
			case EField(recv, _):
				isPureExpr(recv);
			case EUnary(op, inner): (op == "!" || op == "-" || op == "&" || op == "*") && isPureExpr(inner);
			case EBinary(_, left, right): isPureExpr(left) && isPureExpr(right);
			case ERange(start, end): isPureExpr(start) && isPureExpr(end);
			case ECast(inner, _):
				isPureExpr(inner);
			case EIndex(recv, index): isPureExpr(recv) && isPureExpr(index);
			case EStructLit(_, fields):
				allFieldExprsPure(fields);
			case EBlock(block): allBlockStmtsPure(block.stmts) && (block.tail == null || isPureExpr(block.tail));
			case ERaw(_) | ECall(_, _) | EMacroCall(_, _) | EClosure(_, _, _) | EIf(_, _, _) | EMatch(_, _) | EAssign(_, _) | EPinAsyncMove(_) | EAwait(_):
				false;
		};
	}

	function allBlockStmtsPure(stmts:Array<RustStmt>):Bool {
		for (stmt in stmts) {
			if (stmtHasSideEffects(stmt))
				return false;
		}
		return true;
	}

	function stmtHasSideEffects(stmt:RustStmt):Bool {
		return switch (stmt) {
			case SOrigin(_, inner): stmtHasSideEffects(inner);
			case RLet(_, _, _, expr): expr != null && !isPureExpr(expr);
			case RSemi(expr) | RExpr(expr, _):
				!isPureExpr(expr);
			case RReturn(_) | RWhile(_, _) | RLoop(_) | RFor(_, _, _) | RBreak | RContinue:
				true;
		};
	}

	function allFieldExprsPure(fields:Array<RustStructLitField>):Bool {
		for (field in fields) {
			if (!isPureExpr(field.expr))
				return false;
		}
		return true;
	}

	function anyExprHasDirectAssignmentToName(exprs:Array<RustExpr>, name:String):Bool {
		for (expr in exprs) {
			if (exprHasDirectAssignmentToName(expr, name))
				return true;
		}
		return false;
	}

	function anyFieldHasDirectAssignmentToName(fields:Array<RustStructLitField>, name:String):Bool {
		for (field in fields) {
			if (exprHasDirectAssignmentToName(field.expr, name))
				return true;
		}
		return false;
	}

	function anyArmHasDirectAssignmentToName(arms:Array<RustMatchArm>, name:String):Bool {
		for (arm in arms) {
			if (!RustPathAnalysis.patternBindsName(arm.pat, name) && exprHasDirectAssignmentToName(arm.expr, name))
				return true;
		}
		return false;
	}

	function anyExprMentionsName(exprs:Array<RustExpr>, name:String):Bool {
		for (expr in exprs) {
			if (exprMentionsName(expr, name))
				return true;
		}
		return false;
	}

	function anyFieldMentionsName(fields:Array<RustStructLitField>, name:String):Bool {
		for (field in fields) {
			if (exprMentionsName(field.expr, name))
				return true;
		}
		return false;
	}

	function anyArmMentionsName(arms:Array<RustMatchArm>, name:String):Bool {
		for (arm in arms) {
			if (!RustPathAnalysis.patternBindsName(arm.pat, name) && exprMentionsName(arm.expr, name))
				return true;
		}
		return false;
	}

}
