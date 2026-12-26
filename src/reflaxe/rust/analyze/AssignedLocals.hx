package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;

/**
	The locals that surely have a value at the current place of a walk through a function.

	Why
	- A closure can mention `x` of `var x:Int;` before or after `x` has its value. After it, Rust can capture the
	  plain value. Before it, the variable needs storage that the closure shares.
	- An assignment in one branch says nothing about the other: `if (c) x = 1 else { var f = () -> x; x = 2; }`.

	How
	- The walk calls `add` after an assignment and `branches` for the parts of an `if`, a `switch` or a loop. After
	  them only what every part assigned counts. A part that leaves the function or the loop does not take part.
**/
class AssignedLocals {
	var assigned:Map<Int, Bool> = [];
	/** The locals that have a value on some way to the current place. **/
	var possible:Map<Int, Bool> = [];

	public function new() {}

	public function add(id:Int):Void {
		assigned.set(id, true);
		possible.set(id, true);
	}

	public function mayHave(id:Int):Bool
		return possible.exists(id);

	public function has(id:Int):Bool
		return assigned.exists(id);

	/** `complete`: whether one of the parts always runs. **/
	public function branches(parts:Array<TypedExpr>, complete:Bool, walk:TypedExpr->Void):Void {
		var before = assigned;
		var after:Null<Map<Int, Bool>> = complete ? null : before;
		var possibleBefore = possible;
		var possibleAfter = possible.copy();
		for (part in parts) {
			assigned = before.copy();
			possible = possibleBefore.copy();
			walk(part);
			if (leaves(part))
				continue;
			var here = assigned;
			for (id in possible.keys())
				possibleAfter.set(id, true);
			after = after == null ? here : [for (id in after.keys()) if (here.exists(id)) id => true];
		}
		assigned = after ?? before;
		possible = possibleAfter;
	}

	/** Walks the parts of `expression` when it is an `if` or a `switch`. False for any other expression. **/
	public function branch(expression:TypedExpr, walk:TypedExpr->Void):Bool {
		switch (expression.expr) {
			case TIf(condition, yes, no):
				walk(condition);
				branches(no == null ? [yes] : [yes, no], no != null, walk);
			case TSwitch(subject, cases, otherwise):
				walk(subject);
				for (entry in cases)
					for (value in entry.values)
						walk(value);
				var parts = [for (entry in cases) entry.expr];
				if (otherwise != null)
					parts.push(otherwise);
				// Haxe has checked that a `switch` on an enum names every constructor.
				branches(parts, otherwise != null || withoutWrappers(subject).expr.match(TEnumIndex(_)), walk);
			case _:
				return false;
		}
		return true;
	}

	static function withoutWrappers(expression:TypedExpr):TypedExpr
		return switch (expression.expr) {
			case TParenthesis(inner) | TMeta(_, inner): withoutWrappers(inner);
			case _: expression;
		};

	/** Whether nothing runs after `expression`. **/
	static function leaves(expression:TypedExpr):Bool
		return switch (withoutWrappers(expression).expr) {
			case TReturn(_) | TThrow(_) | TBreak | TContinue: true;
			case TBlock(statements): statements.length > 0 && leaves(statements[statements.length - 1]);
			case TIf(_, yes, no): no != null && leaves(yes) && leaves(no);
			case _: false;
		};
}
#end
