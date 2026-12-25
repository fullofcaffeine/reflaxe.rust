package reflaxe.rust.analyze;

#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;

/**
	Enum cases such as `Some(12)` that the program uses as an `Option<Dynamic>`. // dynamic-usage-guard: allow doc text names Haxe's type

	Why
	- Haxe types `Some(12)` as `Option<Int>` and then accepts it as an `Option<Dynamic>`. In Rust the two are // dynamic-usage-guard: allow doc text names Haxe's type
	  different types, and a value of one cannot become the other.

	What
	- A case written at the place that wants the other type is built with that type from the start: its arguments
	  are converted as the arguments of any call are. `wanted` names such cases.
	- Any other value (`var some:Option<Int>`) is converted as a whole (`RustCompiler.enumWithUntypedValues`).

	How
	- Analysis saves a text for each case (`RepresentationUnitSummary.enumCaseSeeds`) before it looks at the
	  arguments of the case; lowering finds the text again by the place of the call (`key`).
**/
class EnumCaseValues {
	/**
		The saved texts (`key#index,index`) of the cases that can give `value` its result.

		`some ? Some(1) : other` is an `Option<Int>` when `other` is one. Then the whole value is converted, so there
		are none. When Haxe already gave the whole value the wanted type, each branch is converted on its own.
	**/
	public static function wanted(value:TypedExpr, expected:Type):Array<String> {
		var found:Array<String> = [];
		function addBranches(branches:Array<TypedExpr>):Void
			for (branch in branches)
				found = found.concat(wanted(branch, expected));
		if (untypedArguments(value.t, expected).length == 0) {
			switch (core(value).expr) {
				case TIf(_, accepted, rejected) if (rejected != null): addBranches([accepted, rejected]);
				case TSwitch(_, cases, fallback): addBranches([for (arm in cases) arm.expr].concat(fallback == null ? [] : [fallback]));
				case TTry(body, catches): addBranches([body].concat([for (handler in catches) handler.expr]));
				case TBlock(expressions) if (expressions.length > 0): addBranches([expressions[expressions.length - 1]]);
				case _:
			}
			return found;
		}
		for (result in results(value))
			switch (core(result)) {
				case call = {expr: TCall({expr: TField(_, FEnum(_, _))}, _)}:
					// Each branch has its own type: `Leaf(1)` beside `Leaf("a")`.
					var own = untypedArguments(call.t, expected);
					if (own.length > 0)
						found.push(key(call) + "#" + own.join(","));
				case {expr: TField(_, FEnum(_, _)) | TConst(TNull) | TThrow(_) | TReturn(_) | TBreak | TContinue}:
				case other:
					if (untypedArguments(other.t, expected).length > 0)
						return [];
			}
		return found;
	}

	/** Names the case that `call` builds by its place. **/
	public static function key(call:TypedExpr):String {
		var place = Context.getPosInfos(call.pos);
		var name = switch (call.expr) {
			case TCall({expr: TField(_, FEnum(enumRef, enumField))}, _): enumRef.toString() + "." + enumField.name;
			case _: "";
		};
		return place.file + ":" + place.min + "-" + place.max + ":" + name;
	}

	/** Splits saved texts into the type argument indexes of each `key`. **/
	public static function byKey(seeds:Array<String>):Map<String, Array<Int>> {
		var found:Map<String, Array<Int>> = [];
		for (seed in seeds) {
			var end = seed.lastIndexOf("#");
			found.set(seed.substr(0, end), [for (index in seed.substr(end + 1).split(",")) Std.parseInt(index)]);
		}
		return found;
	}

	/** The indexes of the type arguments that `given` knows and `wanted`, the same enum, leaves untyped. **/
	public static function untypedArguments(given:Type, wanted:Type):Array<Int>
		return switch [TypeTools.follow(given), TypeTools.follow(wanted)] {
			case [TEnum(givenRef, from), TEnum(wantedRef, to)] if (givenRef.toString() == wantedRef.toString()):
				[for (index in 0...from.length) if (isUntyped(to[index]) && !isUntyped(from[index]) && !isOpen(from[index])) index];
			case _: [];
		};

	/** The enum type `given` with untyped values at `indexes`. **/
	public static function withUntyped(given:Type, indexes:Array<Int>):Type
		return switch (TypeTools.follow(given)) {
			case TEnum(enumRef, arguments):
				TEnum(enumRef, [for (index in 0...arguments.length) indexes.contains(index) ? TDynamic(null) : arguments[index]]);
			case other: other;
		};

	/** The function type of a constructor for one enum type. **/
	public static function constructorType(constructor:EnumField, type:Type):Type
		return switch (TypeTools.follow(type)) {
			case TEnum(enumRef, arguments): TypeTools.applyTypeParameters(constructor.type, enumRef.get().params, arguments);
			case _: constructor.type;
		};

	static function core(value:TypedExpr):TypedExpr
		return switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): core(inner);
			case _: value;
		};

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

	static function isOpen(type:Type):Bool
		return TypeTools.follow(type).match(TMono(_));
}
#end
