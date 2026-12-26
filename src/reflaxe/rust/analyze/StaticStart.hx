package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/**
	Tells which static variables get their value before `main` runs (haxe_rust-1vv1).

	Why
	- Haxe computes every static variable before `main`. `static final ID = Registry.add("a")` adds the
	  entry even when nothing reads `ID`, and `static var start = Sys.time()` is the time of the start.
	- Rust has no code before `main`, so each value lives in a cell that is filled at its first read.
	  That is only the same when nobody can tell when the value was computed.

	What
	- `runsAtStart(value)` is false for a value that is the same at any time and changes nothing else:
	  literals, new arrays, maps and buffers from Haxe's library, functions, and what is built from them.
	- Everything else is true, also a call that turns out to be harmless. That is always correct: `main`
	  then fills the cell first.

	How
	- Changes to locals that the value itself declares, as in `[for (i in 0...3) i * i]`, stay inside it.
**/
class StaticStart {
	public static function runsAtStart(value:TypedExpr):Bool {
		var own:Map<Int, Bool> = [];
		var found = false;
		function visit(e:TypedExpr):Void {
			if (found)
				return;
			switch (e.expr) {
				case TConst(_) | TTypeExpr(_) | TFunction(_) | TIdent(_) | TBreak | TContinue:
				case TLocal(local):
					found = !own.exists(local.id);
				case TVar(local, start):
					own.set(local.id, true);
					if (start != null)
						visit(start);
				case TFor(local, items, body):
					own.set(local.id, true);
					visit(items);
					visit(body);
				case TNew(classRef, _, arguments):
					found = !isLibraryValue(classRef.get());
					for (argument in arguments)
						visit(argument);
				case TCall({expr: TField(_, FEnum(_, _))}, arguments):
					for (argument in arguments)
						visit(argument);
				case TCall({expr: TField(target, FInstance(classRef, _, _))}, arguments) if (isLibraryValue(classRef.get())):
					visit(target);
					for (argument in arguments)
						switch (argument.expr) {
							// `map`, `filter` and `sort` call the function that they get.
							case TFunction(callback):
								for (parameter in callback.args)
									own.set(parameter.v.id, true);
								visit(callback.expr);
							case _: visit(argument);
						}
				case TField({expr: TTypeExpr(_)}, FEnum(_, _)):
				case TField(target, FInstance(classRef, _, fieldRef)) if (isLibraryValue(classRef.get()) && fieldRef.get().kind.match(FVar(_, _))):
					visit(target);
				case TParenthesis(_) | TMeta(_, _) | TArrayDecl(_) | TObjectDecl(_) | TBlock(_) | TBinop(_, _, _) | TUnop(_, _, _) | TIf(_, _, _)
					| TWhile(_, _, _) | TArray(_, _) | TCast(_, null) | TReturn(_):
					TypedExprTools.iter(e, visit);
				case _:
					found = true;
			}
		}
		visit(value);
		return found;
	}

	/** Containers whose constructor and methods only touch the container itself. **/
	static function isLibraryValue(type:ClassType):Bool
		return switch (type.pack.concat([type.name]).join(".")) {
			case "Array" | "String" | "StringBuf" | "EReg" | "haxe.ds.StringMap" | "haxe.ds.IntMap" | "haxe.ds.List" | "haxe.ds.ObjectMap": true;
			case _: false;
		};
}
#end
