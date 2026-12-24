package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;

/** What `trace(value, more...)` prints besides `value`, when the compiler already knows it. **/
typedef KnownTracePosition = {
	/** `Main.hx:5: `, or an empty text for a call without a position. **/
	final prefix:String;

	/** The other traced values, which Haxe keeps in the position's `customParams`. **/
	final extra:Array<TypedExpr>;
}

/**
	Reads the position argument of a `haxe.Log.trace` call.

	Why
	- Haxe rewrites `trace(a, b)` to `haxe.Log.trace(a, {fileName: "Main.hx", lineNumber: 5, ..., customParams: [b]})`.
	  Building that record at run time only to print a text the compiler knows would cost the runtime and slow
	  every trace.

	What
	- `known` returns the text and the extra values for such a record, for `null` and for a missing argument. It
	  returns null for any other position, such as a `?pos:haxe.PosInfos` parameter; then the generated program
	  calls Haxe's own `haxe.Log.trace`.

	How
	- The representation analysis and the lowering both ask here, so they always agree on which values are printed.
**/
class TraceCall {
	public static function known(arguments:Array<TypedExpr>):Null<KnownTracePosition> {
		if (arguments.length < 2)
			return {prefix: "", extra: []};
		return switch (plain(arguments[1]).expr) {
			case TConst(TNull): {prefix: "", extra: []};
			case TObjectDecl(fields):
				var fileName:Null<String> = null;
				var lineNumber:Null<Int> = null;
				var extra:Null<Array<TypedExpr>> = [];
				for (field in fields)
					switch [field.name, plain(field.expr).expr] {
						case ["fileName", TConst(TString(text))]: fileName = text;
						case ["lineNumber", TConst(TInt(number))]: lineNumber = number;
						case ["customParams", TArrayDecl(values)]: extra = values;
						case ["customParams", _]: extra = null;
						case _:
					}
				fileName == null || lineNumber == null || extra == null ? null : {prefix: fileName + ":" + lineNumber + ": ", extra: extra};
			case _: null;
		}
	}

	static function plain(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): plain(inner);
			case _: expression;
		}
	}
}
#end
