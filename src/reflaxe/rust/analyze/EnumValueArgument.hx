package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;

/**
	Finds the enum of the argument of `Type.enumConstructor`, `Type.enumIndex` or `Type.enumParameters`.

	Why / What / How
	- These functions take an `EnumValue`, which this target holds as an untyped value. When the argument is a
	  value of a known enum, the program can ask that enum directly and box nothing.
	- `known` returns the argument without the conversion to `EnumValue`, or null when its enum is not known or
	  the value can be null.
	- The representation analysis and the lowering both ask here, so they agree on when a value is boxed.
**/
class EnumValueArgument {
	public static function isReader(typeFunction:String):Bool {
		return switch (typeFunction) {
			case "enumConstructor" | "enumIndex" | "enumParameters": true;
			case _: false;
		}
	}

	public static function known(argument:TypedExpr):Null<TypedExpr> {
		var value = argument;
		while (true)
			switch (value.expr) {
				case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): value = inner;
				case _: break;
			}
		if (RepresentationTypeAnalyzer.isNullWrapped(value.t))
			return null;
		return switch (TypeTools.follow(value.t)) {
			case TEnum(enumRef, _): value;
			case _: null;
		}
	}
}
#end
