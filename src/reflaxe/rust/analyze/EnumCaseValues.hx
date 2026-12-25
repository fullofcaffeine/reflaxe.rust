package reflaxe.rust.analyze;

#if macro
import haxe.macro.Type;
import haxe.macro.TypeTools;

/** One value of an enum case that must become another type: its place, the value, its declared, present and wanted type. **/
typedef EnumCaseValue = {
	final index:Int;
	final value:TypedExpr;
	final declared:Type;
	final given:Type;
	final wanted:Type;
}

/**
	The values inside `Some(12)` that must become Dynamic when the case is used as an `Option<Dynamic>`. // dynamic-usage-guard: allow doc text names Haxe's type

	Why
	- Haxe types `Some(12)` as `Option<Int>` and then accepts it as an `Option<Dynamic>`. In Rust the two are // dynamic-usage-guard: allow doc text names Haxe's type
	  different types, and a value of one cannot become the other.

	What
	- For a case written at the place that wants the other type, each value can still be converted before it is
	  stored. An existing `Option<Int>` value in a variable is not covered.

	How
	- Analysis saves the conversion of each value and lowering makes the same ones, so both ask this function.
	- A value that holds the enum itself (`Node(value, next)`) is stored behind a shared pointer; such a case is
	  left as it was.
**/
class EnumCaseValues {
	public static function toConvert(value:TypedExpr, wanted:Type):Array<EnumCaseValue> {
		var core = value;
		while (true)
			switch (core.expr) {
				case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): core = inner;
				case _: break;
			}
		return switch [core.expr, TypeTools.follow(core.t), TypeTools.follow(wanted)] {
			case [
				TCall({expr: TField(_, FEnum(_, enumField))}, arguments),
				TEnum(givenRef, given),
				TEnum(wantedRef, applied)
			] if (given.length > 0 && givenRef.toString() == wantedRef.toString() && Lambda.exists(applied, isUntyped)):
				var parameters = givenRef.get().params;
				var declared = switch (TypeTools.follow(enumField.type)) {
					case TFun(found, _): [for (argument in found) argument.t];
					case _: [];
				};
				if (Lambda.exists(declared, type -> TypeTools.follow(type).match(TEnum(_.toString() == givenRef.toString() => true, _))))
					return [];
				var found:Array<EnumCaseValue> = [];
				for (index in 0...arguments.length) {
					if (index >= declared.length)
						break;
					var from = TypeTools.applyTypeParameters(declared[index], parameters, given);
					var to = TypeTools.applyTypeParameters(declared[index], parameters, applied);
					if (isUntyped(to) && !isUntyped(from))
						found.push({
							index: index,
							value: arguments[index],
							declared: declared[index],
							given: from,
							wanted: to
						});
				}
				found;
			case _: [];
		};
	}

	/** The expressions that can give `value` its result: the ends of its branches, arms and blocks. **/
	public static function results(value:TypedExpr):Array<TypedExpr>
		return switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): results(inner);
			case TIf(_, accepted, rejected) if (rejected != null): results(accepted).concat(results(rejected));
			case TSwitch(_, cases, fallback):
				var found = [for (arm in cases) for (result in results(arm.expr)) result];
				fallback == null ? found : found.concat(results(fallback));
			case TTry(body, catches): results(body).concat([for (handler in catches) for (result in results(handler.expr)) result]);
			case TBlock(expressions) if (expressions.length > 0): results(expressions[expressions.length - 1]);
			case _: [value];
		};

	static function isUntyped(type:Type):Bool
		return TypeTools.follow(type).match(TDynamic(_));
}
#end
