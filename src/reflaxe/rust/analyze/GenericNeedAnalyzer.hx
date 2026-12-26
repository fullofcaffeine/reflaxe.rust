package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypeTools;

using haxe.macro.TypedExprTools;
#end

/** What a Rust type parameter must be able to do, as a set of flags. See `GenericNeedAnalyzer`. **/
enum abstract GenericNeed(Int) to Int {
	/** `crate::hx_box::HxBox`: a value of the parameter itself is converted to Dynamic. **/
	var Box = 1; // dynamic-usage-guard: allow doc text above names the Haxe Dynamic type

	/** `Clone + Send + Sync + 'static`: a value holding the parameter is stored as a runtime payload. **/
	var Own = 2;

	/** `hxrt::dynamic::HxToString`: an enum value holding the parameter keeps its Haxe text when boxed. **/
	var Text = 4;

	/**
		`PartialEq`: two values of the parameter are compared with `==` or `!=` (haxe_rust-72j8), or an enum
		value holding the parameter keeps its equality when boxed.
	**/
	var Eq = 8;

	/** `Clone`: a value of the parameter is taken more than once (`GenericReuseAnalyzer`). **/
	var Clone = 16;

	/** `HxBox` with its `hx_read` function: a record field of the parameter's own type is read (haxe_rust-f94f). **/
	var Read = 32;

	/**
		`crate::hx_box::HxNull`: a `Null<T>` is tested for null, and some program type given for `T` has a null of
		its own, such as `Null<Int>` or an object (haxe_rust-m4yf).
	**/
	var Null = 64;

	/**
		`HxBox` with its `hx_unbox` function: an untyped call passes or returns a value of the parameter to or from
		a function in a Dynamic (haxe_rust-wbdt). // dynamic-usage-guard: allow doc text names the Haxe type
	**/
	var Call = 128;

	/**
		A record that is a view of an object writes a field of the type (haxe_rust-xd1s), or an untyped value
		becomes a value of the type (`function load<T>(text):T return haxe.Json.parse(text)`). It gives the parameter
		`Box` and `Call`, also in a program without untyped calls.
	**/
	var Write = 256;

	/**
		`crate::hx_box::HxNullValue`: a `Null<T>` becomes a `T` (`function get():T return map.get(key);`), and some
		program type given for `T` has a null of its own, which the result then is.
	**/
	var NullValue = 512;

	/**
		`crate::hx_box::HxAs<C>` for each constraint of the parameter: a value of `T:Ping` is used as a `Ping`
		(haxe_rust-kzci).
	**/
	var As = 1024;

	/** `crate::hx_box::HxNumber`: the parameter is declared `T:Float` or `T:Int`, so it can be calculated with (haxe_rust-ni3a). **/
	var Number = 2048;

	/**
		No Rust bound: an untyped array becomes an `Array<T>` (`function all<T>(text):Array<T> return haxe.Json.parse(text)`).
		Rust does not see which record type `T` is, so the caller, which knows it, converts the fields of the records
		(haxe_rust-a7j3).
	**/
	var UntypedArray = 4096;

	/**
		`HxBox` where the parameter allows it: an `Array<T>` becomes an untyped value, so its elements need their
		conversion for the text and for untyped reads. A parameter with explicit bounds, and a type that cannot be
		converted, keep a plain box instead of an error. `solve` turns it into `Box`, so no parameter has it at the end.
	**/
	var Element = 8192;

	/**
		`crate::hx_box::HxNullValue`, for a field of type `T` that has no value when its object is made
		(`class Slot<T> { var at:T; function new() {} }`). It comes with `NullValue`, also when no type given for `T`
		has a null: a number then starts at 0 and a `Bool` at `false`, as in a class that is not generic.

		Only `new Slot<Int>()` starts the fields of `Slot`. `class Full<T> extends Slot<T>` makes objects of its own,
		and its constructor can assign the field first, so `new Full<Color>()` does not ask `Color` for a value.
		Code inside a class that makes such an object (`new Slot<T>()`) asks for it on every use of that class.
	**/
	var Start = 16384;

	/**
		`crate::hx_box::HxNullable`: code of the parameter's owner has a `Null<T>` inside a type argument, such as
		`Array<Null<T>>` (haxe_rust-hu81).

		A plain `Null<T>` is an `Option<T>` that the compiler converts where needed. The elements of a shared array
		cannot be converted, so there `Null<T>` is `<T as HxNullable>::Null`, the Rust type of `Null<T>` in code that
		knows `T`: `HxString` for String and `Option<i32>` for Int. Only parameters that receive a type with a null
		of its own have this need; for the others both are `Option<T>`.
	**/
	var Nested = 32768;

	/**
		`hxrt::hxref::HxRefLike`: the value is a shared object whose identity is asked, as `ObjectMap<K, V>` does for its
		keys. It comes only from the `@:rustGeneric` bound of a used function.
	**/
	var Identity = 65536;

	/** The needs that say something about the value itself, not about what it holds. **/
	var ValueOnly = 64 | 512 | 1024 | 2048 | 16384 | 32768 | 65536;

	public static inline var None = 0;
}

/**
	One need that a conversion to Dynamic puts on a type parameter, as plain text and numbers so that a
	saved unit summary can hold it between compile-server requests.
**/
typedef GenericNeedSeed = {
	/** `GenericNeedAnalyzer.parameterId` of the parameter. **/
	var parameter:String;

	var needs:Int;

	/** `file:line` of the conversion, for messages. **/
	var place:String;

	/**
		Whether the value is only turned into text. A parameter whose explicit `@:rustGeneric` bounds do not
		allow boxing keeps its `Debug` text instead of getting an error.
	**/
	var textOnly:Bool;
}

#if (macro || reflaxe_runtime)
/** A type argument given to a parameter somewhere in the program. **/
private typedef GenericUse = {
	/** The use is in library code, where a type that cannot be converted is not the user's mistake. **/
	var optional:Bool;

	/** The use makes an object: `new Slot<Int>()`. **/
	var creates:Bool;

	var parameter:String;
	var argument:Type;
	var pos:Position;
}

/** A type parameter of emitted code: who declares it and the `@:rustGeneric` metadata that may bound it. **/
typedef GenericParameterOwner = {
	var parameter:ClassType;

	/** `Class` or `Class.method`, for messages. **/
	var owner:String;

	/** The owner's metadata, or null when it cannot carry explicit Rust bounds (an abstract). **/
	var meta:Null<MetaAccess>;

	/** Whether this is a parameter of a class without its own Rust bounds. It is always `Send + Sync` in Rust. **/
	var ofClass:Bool;

	var pos:Position;
}

/** A type argument that must implement `HxBox`. Its Rust type decides which implementation is emitted. **/
typedef GenericBoxArgument = {
	var type:Type;
	var pos:Position;

	/** The conversion that needs it (`file:line`). **/
	var place:String;

	/** Only an array of the type is converted, so a type without a conversion is not an error (`GenericNeed.Element`). **/
	var ?asElement:Bool;
}

/** A type given for a parameter whose values are used as its constraint. **/
typedef GenericConstraintArgument = {
	var type:Type;
	var pos:Position;
	var constraint:Type;
}

/** A type argument that cannot satisfy a need. **/
typedef GenericNeedFailure = {
	var message:String;
	var pos:Position;
}

/**
	The answer of `GenericNeedAnalyzer`: which type parameters need which Rust bounds, and which types
	must implement `crate::hx_box::HxBox`. Empty for a program that never boxes an open type parameter.
**/
class GenericNeeds {
	final needs:Map<String, Int>;
	final places:Map<String, String>;
	final answers:Map<String, String>;

	/** Every type argument that reaches a parameter with the `Box` need, in program order. **/
	public final boxArguments:Array<GenericBoxArgument>;

	/** Every type argument that reaches a parameter with the `Null` need, in program order. **/
	public final nullArguments:Array<GenericBoxArgument>;

	/**
		Whether an array becomes an untyped value somewhere in generic code, as an array of a type parameter or as the
		value of one. Its elements then keep their Haxe text.
	**/
	@:allow(reflaxe.rust.analyze.GenericNeedAnalyzer)
	public var openArrays(default, null):Bool = false;

	/** The closed types given for parameters with the `NullValue` need. **/
	public var nullValueArguments:Array<GenericBoxArgument> = [];

	/** The closed types given for parameters with the `Nested` need. **/
	public var nestedArguments:Array<GenericBoxArgument> = [];

	/** The closed types given for parameters with the `Start` need. **/
	public var startArguments:Array<GenericBoxArgument> = [];

	/** The constraints that a parameter with the `As` need must convert to, by `parameterId`. **/
	public final constraints:Map<String, Array<Type>> = [];

	public function constraintsOf(parameter:ClassType):Array<Type> {
		var found = constraints.get(GenericNeedAnalyzer.parameterId(parameter));
		return found == null ? [] : found;
	}

	/** The closed types given for parameters with the `As` need, once for each constraint. **/
	public var constraintArguments:Array<GenericConstraintArgument> = [];

	/** The fields that generic code reads in objects through a record constraint such as `T:{id:Int}`. **/
	public final viewedFields:Map<String, Bool> = [];

	public final failures:Array<GenericNeedFailure>;

	/** The parameters with needs, for checking explicit `@:rustGeneric` bounds. **/
	public final owners:Array<GenericParameterOwner>;

	/** Inferred value structs that reach a needing parameter; the caller must keep them ordinary classes. **/
	public final structs:Array<{classes:Array<ClassType>, pos:Position}>;

	/** Whether the program calls untyped functions or gives an untyped value a function type. **/
	@:allow(reflaxe.rust.analyze.GenericNeedAnalyzer)
	public var untypedCalls(default, null):Bool = false;

	@:allow(reflaxe.rust.analyze.GenericNeedAnalyzer)
	private function new(needs:Map<String, Int>, places:Map<String, String>, owners:Array<GenericParameterOwner>,
			boxArguments:Array<GenericBoxArgument>, nullArguments:Array<GenericBoxArgument>, failures:Array<GenericNeedFailure>, structs:Array<{classes:Array<ClassType>, pos:Position}>) {
		this.needs = needs;
		this.places = places;
		this.owners = owners;
		this.boxArguments = boxArguments;
		this.nullArguments = nullArguments;
		this.failures = failures;
		this.structs = structs;
		answers = [];
		var lines:Map<String, Array<String>> = [];
		for (owner in owners) {
			var key = GenericNeedAnalyzer.parameterKey(owner.parameter);
			if (!lines.exists(key))
				lines.set(key, []);
			lines.get(key).push(owner.owner + "=" + needsOf(owner.parameter));
		}
		for (key => list in lines) {
			list.sort((left, right) -> left < right ? -1 : (left > right ? 1 : 0));
			answers.set(key, list.join(","));
		}
	}

	public static function none():GenericNeeds
		return new GenericNeeds([], [], [], [], [], [], []);

	/** Whether any parameter needs anything. **/
	public inline function isEmpty():Bool
		return owners.length == 0;

	/** Whether any parameter needs a trait of the crate's `hx_box` module. **/
	public function needsBoxModule():Bool
		return needsBoxing() || needsNullTests() || needsNullValues() || needsConstraints() || needsNumbers() || needsNested();

	/** Whether any parameter needs `HxNullable`. **/
	public function needsNested():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.Nested != 0);

	/** Whether any parameter needs `HxNumber`. **/
	public function needsNumbers():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.Number != 0);

	/** Whether any parameter needs `HxAs`. **/
	public function needsConstraints():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.As != 0);

	/** Whether any parameter needs `HxNullValue`. **/
	public function needsNullValues():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.NullValue != 0);

	/** Whether any parameter types a field that has no value when its object is made. **/
	public function needsStartValues():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.Start != 0);

	/** Whether any parameter needs `HxBox`. **/
	public function needsBoxing():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.Box != 0);

	/** Where some type parameter that needs `HxBox` is declared, or null. **/
	public function boxedPlace():Null<Position> {
		var owner = Lambda.find(owners, owner -> needsOf(owner.parameter) & GenericNeed.Box != 0);
		return owner == null ? null : owner.parameter.pos;
	}

	/** Whether any parameter needs `HxNull`. **/
	public function needsNullTests():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.Null != 0);

	/** Whether any parameter needs `HxBox.hx_read`. **/
	public function needsRecordReads():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.Read != 0);

	/** Whether any parameter needs `HxBox.hx_unbox`. **/
	public function needsUnboxing():Bool
		return Lambda.exists(owners, owner -> needsOf(owner.parameter) & GenericNeed.Call != 0);

	/** The `GenericNeed` flags of a type parameter (its `KTypeParameter` class). **/
	public function needsOf(parameter:ClassType):Int {
		if (owners.length == 0)
			return 0;
		var found = needs.get(GenericNeedAnalyzer.parameterId(parameter));
		return found == null ? 0 : found;
	}

	/** Whether `type` mentions a type parameter and every one it mentions has the needs of boxing it. **/
	public function canBox(type:Type, pos:Position):Bool {
		if (owners.length == 0)
			return false;
		var seeds = GenericNeedAnalyzer.seedsOf(type, pos);
		return seeds.length > 0 && !Lambda.exists(seeds, seed -> {
			var found = needs.get(seed.parameter);
			var asked = seed.needs & ~(GenericNeed.Element : Int);
			// Without untyped calls no parameter has this need, and a function is stored as it is.
			if (!untypedCalls)
				asked &= ~(GenericNeed.Call : Int);
			return found == null || found & asked != asked;
		});
	}

	/** The type arguments that the program gives to each parameter, by `parameterId`. **/
	public var given:Map<String, Array<Type>> = [];

	/** The type arguments of every `new Leaf<Int>()`, by the class's `RustStructPolicy.classKey`. **/
	public var created:Map<String, Array<Array<Type>>> = [];

	/** The conversion that gave the parameter its needs (`file:line`). **/
	public function placeOf(parameter:ClassType):String {
		var found = places.get(GenericNeedAnalyzer.parameterId(parameter));
		return found == null ? "" : found;
	}

	/**
		The `generic-needs` read-log answer for a `parameterKey`: `owner=flags` for every parameter with
		that key that needs something, or an empty string.
	**/
	public function answer(key:String):String {
		var found = answers.get(key);
		return found == null ? "" : found;
	}
}

/**
	Finds which type parameters need Rust bounds because a value of an open type is converted to Dynamic.

	Why
	- `static function box<T>(v:T):Dynamic return v` must box `v` as its concrete type would be boxed: a
	  null reference becomes Dynamic null, a class instance keeps its identity and class, an enum value
	  keeps its text and equality. Inside `box` only the bounds of `T` are known, so Rust needs a trait
	  for that conversion, and every type that a caller can pass must implement it.
	- Haxe declares no such bound. The compiler has to find it, and every generic function, method, and
	  class between the conversion and the concrete type needs it too.

	What
	- Input: the seeds that representation analysis saved, one for each type parameter inside a value that
	  crosses into Dynamic (`seedsOf`), and the typed program.
	- Output (`GenericNeeds`): the needs of each parameter, the type arguments that must implement `HxBox`,
	  and the arguments that cannot satisfy a need, with the Haxe position that supplied them.
	- A type parameter also needs the bounds that a class or method with `@:rustGeneric` metadata states, when
	  it is an argument there: `class Holder<T> { var map:Map<String, T>; }` gives `T` the bounds of a map
	  value (haxe_rust-eiyu).
	- A program without seeds and without generic code is not walked at all.

	How
	- `spread` says what a need on a type asks of the type parameters inside it. Boxing `T` needs `Box` on
	  `T`. Boxing `Array<T>`, `Gen<T>` or a function stores a payload that holds `T`, so `T` needs `Own`.
	  Boxing the enum value `Wrap<T>` needs `Own`, `Text`, and `Eq`.
	- Every place that gives a type argument to a parameter is a use: a call or a mention of a generic
	  function (the declared type is matched against the type at that place), `new`, `extends`,
	  `implements`, and the types of fields, signatures, and locals. A generic method and the method it
	  overrides or implements use each other, because Rust needs one contract for both.
	- Needs flow from each parameter to the open parameters of its arguments until nothing changes. The
	  other arguments are the concrete instantiations; they are checked and reported afterwards.
	- A parameter is identified by its declaration position, because two methods named `box` in one module
	  can both declare a `T`. The read-log key leaves the position out (`parameterKey`), so it survives an
	  edit that only moves code; parameters that share a key are answered together.
	- The body of a `@:generic` method is a template that is never emitted, so it is left out; its instances
	  have concrete types. The template of a `@:generic` class is emitted, so it gets its bounds.
**/
class GenericNeedAnalyzer {
	/** The needs that a value satisfies without being stored as a runtime payload. **/
	static inline final COPY_OR_COMPARE:Int = 65536 | 1024 | 512 | 64 | 16 | 8;

	final hasHaxeText:(Type, Position) -> Bool;
	final hasNull:(Type, Position) -> Bool;
	final ownNullable:(Type, Position) -> Bool;
	final typeProblem:Type->Null<String>;
	final isKept:ClassType->Bool;
	final declaredNeeds:GenericParameterOwner->Null<Int>;

	final owners:Map<String, GenericParameterOwner> = [];
	final ownerOrder:Array<String> = [];
	final uses:Array<GenericUse> = [];
	final usesByParameter:Map<String, Array<GenericUse>> = [];
	final needs:Map<String, Int> = [];
	final places:Map<String, String> = [];

	function new(hasHaxeText:(Type, Position) -> Bool, hasNull:(Type, Position) -> Bool, ownNullable:(Type, Position) -> Bool,
			typeProblem:Type->Null<String>, isKept:ClassType->Bool,
			declaredNeeds:GenericParameterOwner->Null<Int>) {
		this.declaredNeeds = declaredNeeds;
		this.hasHaxeText = hasHaxeText;
		this.hasNull = hasNull;
		this.ownNullable = ownNullable;
		this.typeProblem = typeProblem;
		this.isKept = isKept;
	}

	/**
		Computes the needs of the program.

		- `hasHaxeText` says whether a closed type prints its Haxe text through hxrt.
		- `hasNull` says whether a closed type holds null in its own Rust form.
		- `ownNullable` says whether `Null` of a closed type is not simply an `Option` of it, as for a parent class in metal.
		- `typeProblem` says why a closed type cannot be stored as a payload, or null when it can.
		- `isKept` says whether dead-code elimination kept a class.
		- `declaredNeeds` says which needs an owner's explicit `@:rustGeneric` bounds satisfy, or null when it
		  has none.
	**/
	public static function analyze(seeds:Array<GenericNeedSeed>, moduleTypes:Array<ModuleType>, hasHaxeText:(Type, Position) -> Bool,
			hasNull:(Type, Position) -> Bool, ownNullable:(Type, Position) -> Bool, typeProblem:Type->Null<String>, isKept:ClassType->Bool, declaredNeeds:GenericParameterOwner->Null<Int>,
			otherModules:Array<ModuleType>):GenericNeeds {
		if (seeds.length == 0 && !Lambda.exists(moduleTypes, declaresParameters))
			return GenericNeeds.none();
		var analyzer = new GenericNeedAnalyzer(hasHaxeText, hasNull, ownNullable, typeProblem, isKept, declaredNeeds);
		for (moduleType in moduleTypes)
			analyzer.collectModuleType(moduleType);
		// `sys.db.ResultSet` uses `List<Dynamic>`, so `List` has to work for that type too. // dynamic-usage-guard: allow doc text names a library type
		analyzer.usesOnly = true;
		for (moduleType in otherModules)
			analyzer.collectModuleType(moduleType);
		return analyzer.solve(seeds);
	}

	static function declaresParameters(moduleType:ModuleType):Bool {
		return switch (moduleType) {
			case TClassDecl(classRef):
				var classType = classRef.get();
				classType.params.length > 0
				|| Lambda.exists(classType.fields.get(), field -> field.params.length > 0)
				|| Lambda.exists(classType.statics.get(), field -> field.params.length > 0);
			case _: false;
		}
	}

	/** The seed of a program that calls untyped functions. Without it, `Call` needs are dropped. **/
	public static function untypedCallSeed():GenericNeedSeed
		return {parameter: UNTYPED_CALL, needs: GenericNeed.Call, place: "", textOnly: false};

	static inline final UNTYPED_CALL = "@call";

	/** The seeds of one value of `type` that is converted to Dynamic at `pos`. **/
	public static function seedsOf(type:Type, pos:Position, textOnly:Bool = false):Array<GenericNeedSeed>
		return needSeedsOf(type, GenericNeed.Box, pos, textOnly);

	/**
		The seeds of comparing two operands with `==` or `!=` at `pos` (haxe_rust-72j8).

		A test against `null` asks the value itself, and hxrt compares a value whose other side is not generic.
		An enum value compares its arguments, so `Wrap<T>` needs the same as `T`.
	**/
	public static function equalitySeedsOf(left:Type, right:Type, pos:Position):Array<GenericNeedSeed> {
		var seeds = needSeedsOf(left, GenericNeed.Eq, pos);
		return seeds.length == 0 || needSeedsOf(right, GenericNeed.Eq, pos).length == 0 ? [] : seeds;
	}

	/** The element type when `type` is an `Array`, else null. **/
	public static function arrayElement(type:Type):Null<Type> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, [element]) if (classRef.get().pack.length == 0 && classRef.get().name == "Array"): element;
			case _: null;
		};
	}

	/** The seed of testing a value of `type` for null at `pos`: only for `Null<T>` of a type parameter. **/
	public static function nullTestSeedsOf(type:Type, pos:Position):Array<GenericNeedSeed>
		return nullableParameter(type) == null ? [] : needSeedsOf(type, GenericNeed.Null, pos);

	/** Whether `type` is a `Null<X>`, also behind a typedef. **/
	static function isWrittenNull(type:Null<Type>):Bool
		return switch (type) {
			case TLazy(force): isWrittenNull(force());
			case TMono(ref): isWrittenNull(ref.get());
			case TType(_, _): isWrittenNull(TypeTools.follow(type, true));
			case TAbstract(abstractRef, _): isNullAbstract(abstractRef.get());
			case _: false;
		};

	/** The type parameter `T` when `type` is `Null<T>`, else null. **/
	public static function nullableParameter(type:Null<Type>):Null<ClassType> {
		return switch (type) {
			case null: null;
			case TLazy(force): nullableParameter(force());
			case TMono(ref): nullableParameter(ref.get());
			case TType(_, _): nullableParameter(TypeTools.follow(type, true));
			case TAbstract(abstractRef, [inner]) if (isNullAbstract(abstractRef.get())):
				var parameter = openParameter(inner);
				parameter == null ? nullableParameter(inner) : parameter;
			case _: null;
		};
	}

	/** The classes, interfaces and records that a type parameter's declaration requires (`T:Ping`). **/
	public static function constraintsOf(parameter:ClassType):Array<Type> {
		return switch (parameter.kind) {
			case KTypeParameter(constraints):
				[for (constraint in constraints) if (switch (TypeTools.follow(constraint)) {
					case TInst(_.get() => {module: "String", name: "String"}, _): true;
					case TInst(classRef, _): !classRef.get().isExtern && !classRef.get().kind.match(KTypeParameter(_));
					case TAnonymous(anonymous): anonymous.get().fields.length > 0;
					case _: false;
				}) constraint];
			case _: [];
		};
	}

	/** The type parameter `T` when `type` is `T` or `Null<T>` and `T` is declared `T:Float` or `T:Int`, else null. **/
	public static function numberParameter(type:Null<Type>):Null<ClassType> {
		var parameter = nullableParameter(type) ?? openParameter(type);
		return parameter != null && isNumberParameter(parameter) ? parameter : null;
	}

	static function isNumberParameter(parameter:ClassType):Bool
		return switch (parameter.kind) {
			case KTypeParameter(constraints): Lambda.exists(constraints, constraint -> isInt(constraint) || isFloat(constraint));
			case _: false;
		};

	static function isInt(type:Type):Bool
		return TypeTools.follow(type).match(TAbstract(_.get() => {module: "StdTypes", name: "Int"}, _));

	static function isFloat(type:Type):Bool
		return TypeTools.follow(type).match(TAbstract(_.get() => {module: "StdTypes", name: "Float"}, _));

	/** The callee of a generated call that converts between a number parameter and Int or Float. Its type says to what. **/
	public static inline final AS_NUMBER = "__hx_number";

	static function asNumber(value:TypedExpr, type:Type):TypedExpr {
		var callee:TypedExpr = {expr: TIdent(AS_NUMBER), pos: value.pos, t: TFun([{name: "value", opt: false, t: value.t}], type)};
		return {expr: TCall(callee, [value]), pos: value.pos, t: type};
	}

	/**
		The same expression with the operands of a calculation on number parameters converted to one type
		(haxe_rust-ni3a). Returns `expression` itself when nothing changes.

		Why
		- With `T:Float`, Haxe accepts `v * 2`, `v < 1.5`, `total += v` and `Math.sqrt(v)`. Rust has no operator for
		  two different types.

		What
		- Haxe gives `v * 2` the type `T`, so an Int operand becomes a `T` and the result keeps Int arithmetic when
		  `T` is Int. With a Float operand, with another number parameter and in a division, both become Float.
		- `Null<T>` operands become `T`; null throws. `==` keeps them, because it may ask for null.
	**/
	public static function withNumberOperands(expression:TypedExpr):TypedExpr {
		final int = Context.getType("Int");
		final float = Context.getType("Float");
		function present(value:TypedExpr):TypedExpr {
			var parameter = nullableParameter(value.t);
			return parameter == null ? value : asNumber(value, nullContent(value.t));
		}
		function to(value:TypedExpr, type:Type):TypedExpr
			return numberParameter(value.t) == null ? value : asNumber(present(value), type);
		function withArguments(arguments:Array<TypedExpr>, callee:Type):Array<TypedExpr> {
			var parameters = switch (TypeTools.follow(callee)) {
				case TFun(found, _): found;
				case _: return arguments;
			};
			var changed = false;
			var converted = [
				for (index in 0...arguments.length) {
					var argument = arguments[index];
					var wanted = index < parameters.length ? parameters[index].t : null;
					var result = wanted == null || numberParameter(argument.t) == null ? argument : isFloat(wanted) ? to(argument,
						float) : isInt(wanted) ? to(argument, int) : argument;
					if (result != argument)
						changed = true;
					result;
				}
			];
			return changed ? converted : arguments;
		}
		switch (expression.expr) {
			case TBinop(op, left, right):
				var leftNumber = numberParameter(left.t);
				var rightNumber = numberParameter(right.t);
				if (leftNumber == null && rightNumber == null)
					return expression;
				function rebuilt(newLeft:TypedExpr, newRight:TypedExpr):TypedExpr
					return newLeft == left
						&& newRight == right ? expression : {
							expr: TBinop(op, newLeft, newRight),
							pos: expression.pos,
							// Haxe gives `a + b` the type `Null<T>` when an operand may be null, but a sum is a number.
							t: op.match(OpAssignOp(_)) ? expression.t : nullContent(expression.t)
						};
				return switch (op) {
					case OpAssignOp(OpAdd | OpSub | OpMult | OpMod | OpDiv):
						if (leftNumber != null) rebuilt(left,
							rightNumber != null ? present(right) : isInt(right.t) ? asNumber(right,
								nullContent(left.t)) : right); else if (isFloat(left.t)) rebuilt(left, to(right, float)); else if (isInt(left.t)) rebuilt(left,
							to(right, int)); else expression;
					case OpAdd | OpSub | OpMult | OpMod | OpDiv | OpLt | OpLte | OpGt | OpGte | OpEq | OpNotEq:
						var equality = op.match(OpEq | OpNotEq);
						if (leftNumber != null && rightNumber != null) {
							var same = parameterId(leftNumber) == parameterId(rightNumber);
							if (op == OpDiv || !same) rebuilt(to(left, float),
								to(right, float)); else if (equality) expression; else rebuilt(present(left), present(right));
						} else {
							var other = leftNumber == null ? left : right;
							if (op == OpDiv && isInt(other.t) || isFloat(other.t)) rebuilt(to(left, float), to(right, float)); else if (isInt(other.t)
								&& !other.expr.match(TConst(TNull))) {
								var number = nullContent((leftNumber == null ? right : left).t);
								leftNumber == null ? rebuilt(asNumber(left, number), present(right)) : rebuilt(present(left), asNumber(right, number));
							} else expression;
						}
					case OpAnd | OpOr | OpXor | OpShl | OpShr | OpUShr: rebuilt(to(left, int), to(right, int));
					case _: expression;
				};
			case TCall(callee, arguments) if (!callee.expr.match(TIdent(_))):
				var converted = withArguments(arguments, callee.t);
				return converted == arguments ? expression : {expr: TCall(callee, converted), pos: expression.pos, t: expression.t};
			case TUnop(OpNegBits, postfix, value) if (numberParameter(value.t) != null):
				return {expr: TUnop(OpNegBits, postfix, to(value, int)), pos: expression.pos, t: expression.t};
			case TArray(array, index) if (numberParameter(index.t) != null):
				return {expr: TArray(array, to(index, int)), pos: expression.pos, t: expression.t};
			case TCast(value, null) if (numberParameter(value.t) != null && (isFloat(expression.t) || isInt(expression.t))):
				return to(value, expression.t);
			case _:
				return expression;
		}
	}

	/** `T` for `Null<T>`; any other type is itself. **/
	public static function nullContent(type:Type):Type
		return switch (type) {
			case TMono(ref) if (ref.get() != null): nullContent(ref.get());
			case TLazy(force): nullContent(force());
			case TType(_, _): nullContent(TypeTools.follow(type, true));
			case TAbstract(abstractRef, [inner]) if (isNullAbstract(abstractRef.get())): nullContent(inner);
			case _: type;
		};

	/** The constraint through which a value of the open type `type`, or `Null` of it, is used as a `wanted`, or null. **/
	public static function constraintFor(type:Type, wanted:Type):Null<Type> {
		var parameter = openParameter(nullContent(type));
		return parameter == null
			|| openParameter(nullContent(wanted)) != null ? null : Lambda.find(constraintsOf(parameter), constraint -> TypeTools.unify(constraint, wanted));
	}

	/** The callee of a generated call that gives a value of a type parameter as its constraint. **/
	public static inline final AS_CONSTRAINT = "__hx_as";

	/**
		The same expression with a receiver of a constrained type parameter converted to the constraint that declares
		the field: `v.ping()` becomes `__hx_as(v).ping()`. Returns `expression` itself when nothing changes. The
		conversion is a call, not a cast, because lowering looks through casts.
	**/
	public static function withConstrainedReceiver(expression:TypedExpr):TypedExpr {
		function field(target:TypedExpr):TypedExpr {
			switch (target.expr) {
				case TField(receiver, access):
					var parameter = openParameter(nullContent(receiver.t));
					if (parameter == null)
						return target;
					var name = switch (access) {
						case FInstance(_, _, fieldRef) | FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get().name;
						// Haxe reads `item.size` as `item.get_size()` when the record declares `size(get, never)`.
						case FDynamic(accessor) if (StringTools.startsWith(accessor, "get_") || StringTools.startsWith(accessor, "set_")): accessor.substr(4);
						case _: return target;
					};
					for (constraint in constraintsOf(parameter)) {
						var declares = switch (TypeTools.follow(constraint)) {
							case TInst(classRef, _): declaresField(classRef.get(), name);
							case TAnonymous(anonymous): Lambda.exists(anonymous.get().fields, found -> found.name == name);
							case _: false;
						};
						if (declares)
							return {expr: TField(asConstraint(receiver, constraint), access), pos: target.pos, t: target.t};
					}
					return target;
				case TParenthesis(inner):
					var changed = field(inner);
					return changed == inner ? target : changed;
				case _:
					return target;
			}
		}
		return switch (expression.expr) {
			case TField(_, _): field(expression);
			case TCall(callee, arguments):
				var changed = field(callee);
				changed == callee ? expression : {expr: TCall(changed, arguments), pos: expression.pos, t: expression.t};
			case TBinop(op = OpAssign | OpAssignOp(_), left, right):
				var changed = field(left);
				changed == left ? expression : {expr: TBinop(op, changed, right), pos: expression.pos, t: expression.t};
			case TUnop(op = OpIncrement | OpDecrement, postFix, operand):
				var changed = field(operand);
				changed == operand ? expression : {expr: TUnop(op, postFix, changed), pos: expression.pos, t: expression.t};
			case TBinop(op, left, right) if (textOperands(expression).length > 0):
				var texts = textOperands(expression);
				function text(operand:TypedExpr):TypedExpr
					return texts.contains(operand) ? asConstraint(operand, textConstraint(operand.t)) : operand;
				{expr: TBinop(op, text(left), text(right)), pos: expression.pos, t: expression.t};
			case TSwitch(subject, cases, otherwise) if (textOperands(expression).length > 0):
				{expr: TSwitch(asConstraint(subject, textConstraint(subject.t)), cases, otherwise), pos: expression.pos, t: expression.t};
			case _: expression;
		};
	}

	/** `String` when `type` is a parameter declared `K:String`, else null. **/
	static function textConstraint(type:Type):Null<Type> {
		var parameter = openParameter(type);
		return parameter == null ? null : Lambda.find(constraintsOf(parameter), isText);
	}

	static function isText(type:Type):Bool
		return TypeTools.follow(type).match(TInst(_.get() => {module: "String", name: "String"}, _));

	/**
		The operands of a comparison or switch that must be read as text: `key == "id"` and `a < b` with
		`K:String`. Two values of the same `K` are compared for equality as they are.
	**/
	public static function textOperands(expression:TypedExpr):Array<TypedExpr> {
		return switch (expression.expr) {
			case TBinop(op = OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, left, right):
				var leftIsKey = textConstraint(left.t) != null;
				var rightIsKey = textConstraint(right.t) != null;
				var ordered = !op.match(OpEq | OpNotEq);
				if (leftIsKey && rightIsKey) ordered ? [left, right] : []; else if (leftIsKey && isText(right.t)) [left]; else if (rightIsKey
					&& isText(left.t)) [right]; else [];
			case TSwitch(subject, _, _) if (textConstraint(subject.t) != null): [subject];
			case _: [];
		};
	}

	static function asConstraint(value:TypedExpr, constraint:Type):TypedExpr {
		var callee:TypedExpr = {expr: TIdent(AS_CONSTRAINT), pos: value.pos, t: TFun([{name: "value", opt: false, t: value.t}], constraint)};
		return {expr: TCall(callee, [value]), pos: value.pos, t: constraint};
	}

	static function declaresField(classType:ClassType, name:String):Bool {
		return TypeTools.findField(classType, name) != null
			|| Lambda.exists(classType.interfaces, implemented -> declaresField(implemented.t.get(), name));
	}

	/** The seeds that `wanted` on one value of `type` gives its type parameters. **/
	public static function needSeedsOf(type:Type, wanted:GenericNeed, pos:Position, textOnly:Bool = false):Array<GenericNeedSeed> {
		var byParameter:Map<String, Int> = [];
		var order:Array<String> = [];
		spread(type, wanted, (parameter, needs) -> {
			var id = parameterId(parameter);
			if (!byParameter.exists(id)) {
				byParameter.set(id, 0);
				order.push(id);
			}
			byParameter.set(id, byParameter.get(id) | needs);
		});
		if (order.length == 0)
			return [];
		var info = Context.getPosInfos(pos);
		var place = haxe.io.Path.withoutDirectory(info.file) + ":" + haxe.macro.PositionTools.toLocation(pos).range.start.line;
		return [for (id in order) {parameter: id, needs: byParameter.get(id), place: place, textOnly: textOnly}];
	}

	/**
		The seeds of reading a record field of `type` at `pos` (haxe_rust-f94f).

		The Rust type of a record does not mention its field types, so the read must know how the concrete type is
		stored. A field typed `T` or `Null<T>` asks the concrete type itself (`Read`). Any other type is stored as
		its own Rust type, which only needs the bounds of a payload.
	**/
	public static function recordReadSeedsOf(type:Type, pos:Position):Array<GenericNeedSeed> {
		return openParameter(withoutNull(type)) != null ? needSeedsOf(type,
			cast((GenericNeed.Box : Int) | GenericNeed.Read), pos) : needSeedsOf(type, GenericNeed.Own, pos);
	}

	/** The type parameter `T` that `type` holds as `Array<T>`, at any depth of arrays, or null. **/
	public static function arrayParameter(type:Type):Null<ClassType> {
		return switch (TypeTools.follow(withoutNull(type))) {
			case TInst(_.get() => {name: "Array", pack: []}, [element]): openParameter(withoutNull(element)) ?? arrayParameter(element);
			case _: null;
		};
	}

	/** The type parameters inside a value of `type` that its Rust payload holds. **/
	public static function openParameters(type:Type):Array<ClassType> {
		var found:Map<String, ClassType> = [];
		spread(type, GenericNeed.Own, (parameter, _) -> found.set(parameterId(parameter), parameter));
		return [for (parameter in found) parameter];
	}

	/** Identifies a type parameter in this compilation: its key and where it is declared. **/
	public static function parameterId(parameter:ClassType):String
		return parameterKey(parameter) + "@" + Context.getPosInfos(parameter.pos).min;

	/** `module|owner.Name`: the owner is the class or abstract path, or only the method's name. **/
	public static function parameterKey(parameter:ClassType):String
		return parameter.module + "|" + parameter.pack.concat([parameter.name]).join(".");

	/** The type parameter that `type` is, past typedefs and lazy types, or null. **/
	public static function openParameter(type:Null<Type>):Null<ClassType> {
		return switch (type) {
			case null: null;
			case TLazy(force): openParameter(force());
			case TMono(ref): openParameter(ref.get());
			case TType(_, _): openParameter(TypeTools.follow(type, true));
			case TInst(classRef, _):
				var classType = classRef.get();
				classType.kind.match(KTypeParameter(_)) ? classType : null;
			case _: null;
		};
	}

	/**
		Whether `cast value` turns a value of another, typed kind into a type parameter, as `cast widget` does in
		`find<T:Widget>(type:Class<T>):Array<T>`. Rust cannot see that the two types are the same at run time.
	**/
	public static function castsToParameter(value:TypedExpr, target:Type):Bool {
		var wanted = openParameter(withoutNull(target));
		if (wanted == null || TypeTools.follow(value.t).match(TDynamic(_) | TMono(_)))
			return false;
		var given = openParameter(withoutNull(value.t));
		return (given == null || parameterId(given) != parameterId(wanted)) && !value.expr.match(TConst(TNull));
	}

	/** The type parameter `T` in `items.resize(length)` on an `Array<T>`, or null for every other expression. **/
	public static function resizedOpenElement(call:TypedExpr):Null<Type> {
		var element = resizedElement(call);
		return element != null && openParameter(element) != null ? element : null;
	}

	/** The element type of the array in `items.resize(length)`, or null for every other expression. **/
	public static function resizedElement(call:TypedExpr):Null<Type> {
		return switch (call.expr) {
			case TCall({expr: TField(array, FInstance(_.get() => {name: "Array", pack: []}, _, _.get().name => "resize"))}, [_]):
				switch (TypeTools.follow(array.t)) {
					case TInst(_, [element]): element;
					case _: null;
				}
			case _: null;
		};
	}

	/** `type` with every type parameter replaced by Dynamic, so closed-type questions can be asked about it. **/
	static function closed(type:Type):Type {
		// `TypeTools.map` fails on a plain Dynamic, whose inner type is null.
		return type.match(TDynamic(_)) || openParameter(type) != null ? TDynamic(null) : TypeTools.map(type, closed);
	}

	/** The needs with which a value itself becomes an untyped value. **/
	static inline final CONVERTED = (GenericNeed.Box : Int) | GenericNeed.Element;

	static function nullOf(type:Type):Type
		return switch (haxe.macro.Context.getType("Null")) {
			case TAbstract(nullRef, _): TAbstract(nullRef, [type]);
			case _: type;
		};

	static function isNullAbstract(abstractType:AbstractType):Bool
		return abstractType.pack.length == 0 && abstractType.name == "Null";

	static function isArray(type:Type):Bool
		return switch (withoutNull(type)) {
			case TInst(classRef, [_]): classRef.get().pack.length == 0 && classRef.get().name == "Array";
			case _: false;
		};

	/**
		Reports the needs that a need on `type` puts on each type parameter inside it.

		A plain anonymous record holds its fields as already boxed values, so its own type arguments do not
		reach the payload. A structural iterator is a typed Rust value and does.

		`asBound` says that `type` fills in a type parameter with these needs as Rust bounds. An array then has
		text only when its elements do; an array that is printed directly converts its elements instead.
	**/
	static function spread(type:Type, needs:Int, onParameter:(ClassType, Int) -> Void, asBound:Bool = false):Void {
		var active:Map<String, Bool> = [];
		// What a value inside a payload needs. Copying the payload copies what it holds.
		inline function inside(need:Int):Int
			return need & ~COPY_OR_COMPARE == 0 ? need : GenericNeed.Own;
		function visit(current:Null<Type>, need:Int):Void {
			if (current == null || need == 0)
				return;
			switch (current) {
				case TMono(ref):
					visit(ref.get(), need);
				case TLazy(force):
					visit(force(), need);
				case TType(_, _):
					// A typedef can mention itself, for example a function type that returns the same function type.
					var key = "typedef " + TypeTools.toString(current) + need;
					if (active.exists(key))
						return;
					active.set(key, true);
					visit(TypeTools.follow(current, true), need);
					active.remove(key);
				case TInst(classRef, params):
					var classType = classRef.get();
					if (classType.kind.match(KTypeParameter(_))) {
						onParameter(classType, need);
						return;
					}
					// Objects are compared by identity, which asks nothing of their type arguments. Nor does
					// their own null.
					var held = need & ~((GenericNeed.Eq : Int) | GenericNeed.ValueOnly);
					var element = need & CONVERTED != 0 && classType.pack.length == 0 && classType.name == "Array" ? (GenericNeed.Element : Int) : 0;
					for (param in params)
						visit(param, held == 0 ? 0 : inside(held) | element | (asBound && isArray(current) ? need & GenericNeed.Text : 0));
				case TEnum(_, params):
					var inner = need & ~(GenericNeed.ValueOnly : Int);
					if (need & CONVERTED != 0)
						inner = (inner & ~((GenericNeed.Box : Int) | GenericNeed.Element | GenericNeed.Read | GenericNeed.Call | GenericNeed.Write)) | GenericNeed.Own | GenericNeed.Text | GenericNeed.Eq;
					// The text of `Two(items)` comes from the bound of its type arguments.
					var wasBound = asBound;
					asBound = true;
					for (param in params)
						visit(param, inner);
					asBound = wasBound;
				// A function value and a record are shared handles, so copying or comparing one needs nothing from `T`.
				case TFun(_, _) | TAnonymous(_) if (need & ~COPY_OR_COMPARE == 0):
				case TFun(args, ret) if (asBound):
					// The conversion of a function type (`HxBox`) asks nothing of the types in its signature.
					for (part in [for (arg in args) arg.t].concat([ret]))
						visit(part, GenericNeed.Own);
				case TFun(args, ret):
					// An untyped call converts the arguments and the result.
					for (part in [for (arg in args) arg.t].concat([ret]))
						visit(part, need & GenericNeed.Box != 0 && openParameter(withoutNull(part)) != null ? (GenericNeed.Own : Int) | GenericNeed.Call : GenericNeed.Own);
					// An array result is converted with the operations of its element type.
					if (need & GenericNeed.Box != 0 && isArray(ret))
						visit(ret, (GenericNeed.Own : Int) | GenericNeed.Element);
				case TAnonymous(anonymous):
					var fields = anonymous.get().fields;
					if (Lambda.exists(fields, field -> field.kind.match(FMethod(_))))
						for (field in fields)
							visit(field.type, GenericNeed.Own);
				case TAbstract(abstractRef, params):
					var abstractType = abstractRef.get();
					if (isNullAbstract(abstractType)) {
						visit(params[0], need & ~((GenericNeed.NullValue : Int) | GenericNeed.As | GenericNeed.Start));
						return;
					}
					if (abstractType.meta.has(":coreType")) {
						var held = need & ~(GenericNeed.ValueOnly : Int);
						for (param in params)
							visit(param, held == 0 ? 0 : inside(held));
						return;
					}
					// An abstract over a type that mentions the abstract again would never end.
					var key = abstractType.module + "." + abstractType.name + "<" + [for (param in params) TypeTools.toString(param)].join(",") + ">"
						+ need;
					if (active.exists(key))
						return;
					active.set(key, true);
					visit(TypeTools.applyTypeParameters(abstractType.type, abstractType.params, params), need);
					active.remove(key);
				case TDynamic(_):
			}
		}
		visit(type, needs);
	}

	/**
		Whether a class has a field such as `Array<T>`. Code that reads the fields of an untyped object converts such an
		array too, although no expression of the program does (haxe_rust-sbsl).
	**/
	var hasOpenArrayField = false;

	static function isOpenArray(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(_.get() => {pack: [], name: "Array"}, [element]):
				var inner = withoutNull(element);
				openParameter(inner) != null || isOpenArray(inner);
			case _: false;
		};
	}

	/** The type arguments of every created object (`GenericNeeds.created`). **/
	final created:Map<String, Array<Array<Type>>> = [];

	/** Whether the class being read only shows which types it gives to other classes (`analyze`). **/
	var usesOnly = false;

	function addOwner(parameters:Array<TypeParameter>, owner:String, meta:Null<MetaAccess>, pos:Position, ofClass:Bool = false):Void {
		if (usesOnly)
			return;
		for (parameter in parameters) {
			var classType = openParameter(parameter.t);
			if (classType == null)
				continue;
			var id = parameterId(classType);
			if (owners.exists(id))
				continue;
			owners.set(id, {
				parameter: classType,
				owner: owner,
				meta: meta,
				ofClass: ofClass,
				pos: pos
			});
			ownerOrder.push(id);
		}
	}

	function addUse(parameter:ClassType, argument:Type, pos:Position, creates:Bool = false):Void {
		var id = parameterId(parameter);
		var same = openParameter(argument);
		if (same != null && parameterId(same) == id)
			return;
		var use:GenericUse = {parameter: id, argument: argument, pos: pos, optional: usesOnly, creates: creates};
		uses.push(use);
		if (!usesByParameter.exists(id))
			usesByParameter.set(id, []);
		usesByParameter.get(id).push(use);
	}

	function addUses(parameters:Array<TypeParameter>, arguments:Array<Type>, pos:Position, creates:Bool = false):Void {
		for (index in 0...parameters.length) {
			var parameter = index < arguments.length ? openParameter(parameters[index].t) : null;
			if (parameter != null)
				addUse(parameter, arguments[index], pos, creates);
		}
	}

	/** The needs that `@:rustGeneric` metadata states for the parameters of a used class or method. **/
	final stated:Map<String, Int> = [];

	/** Remembers the bounds that `meta` states for `parameters`. **/
	function addStated(parameters:Array<TypeParameter>, meta:MetaAccess, pos:Position):Void {
		if (parameters.length == 0 || !meta.has(":rustGeneric") || meta.has(":rustInferBounds"))
			return;
		for (parameter in parameters) {
			var classType = openParameter(parameter.t);
			if (classType == null || stated.exists(parameterId(classType)))
				continue;
			var needs = declaredNeeds({parameter: classType, owner: "", meta: meta, ofClass: false, pos: pos});
			stated.set(parameterId(classType), needs == null ? 0 : needs & STATED);
		}
	}

	/** The stated bounds that a caller's own type parameter must repeat. **/
	static inline final STATED = (GenericNeed.Own : Int) | GenericNeed.Clone | GenericNeed.Eq | GenericNeed.Text | GenericNeed.Identity;

	/** The typedef comparisons that `matchTypes` is inside. **/
	final openedPairs:Map<String, Bool> = [];

	/** Matches a declared type against its type at a use, and records each parameter's argument. **/
	function matchTypes(declared:Null<Type>, used:Null<Type>, pos:Position):Void {
		if (declared == null || used == null)
			return;
		switch (declared) {
			case TMono(ref):
				matchTypes(ref.get(), used, pos);
				return;
			case TLazy(force):
				matchTypes(force(), used, pos);
				return;
			case TInst(classRef, _) if (classRef.get().kind.match(KTypeParameter(_))):
				var bound = used;
				while (true) {
					switch (bound) {
						case TLazy(force):
							bound = force();
							continue;
						case TMono(ref):
							bound = ref.get();
							// Haxe leaves the argument open when only untyped values decide it: `each(map)` with a
							// `StringMap<Dynamic>`. Rust then infers hxrt's Dynamic for it. // dynamic-usage-guard: allow documentation names untyped values
							if (bound == null)
								bound = Context.getType("Dynamic"); // dynamic-usage-guard: allow the argument is an untyped value
							continue;
						case _:
					}
					break;
				}
				addUse(classRef.get(), bound, pos);
				return;
			case _:
		}
		switch (used) {
			case TMono(ref):
				matchTypes(declared, ref.get(), pos);
				return;
			case TLazy(force):
				matchTypes(declared, force(), pos);
				return;
			case _:
		}
		function pairs(left:Array<Type>, right:Array<Type>):Void {
			for (index in 0...left.length)
				if (index < right.length)
					matchTypes(left[index], right[index], pos);
		}
		switch [declared, used] {
			case [TType(leftRef, left), TType(rightRef, right)] if (sameType(leftRef.get(), rightRef.get())):
				pairs(left, right);
			case [TType(_, _), _] | [_, TType(_, _)]:
				// Two typedefs with the same recursive shape would be opened in turn without end.
				var key = TypeTools.toString(declared) + " ~ " + TypeTools.toString(used);
				if (openedPairs.exists(key))
					return;
				openedPairs.set(key, true);
				if (declared.match(TType(_, _)))
					matchTypes(TypeTools.follow(declared, true), used, pos);
				else
					matchTypes(declared, TypeTools.follow(used, true), pos);
				openedPairs.remove(key);
			case [TInst(leftRef, left), TInst(rightRef, right)] if (sameType(leftRef.get(), rightRef.get())):
				pairs(left, right);
			case [TEnum(leftRef, left), TEnum(rightRef, right)] if (sameType(leftRef.get(), rightRef.get())):
				pairs(left, right);
			case [TAbstract(leftRef, left), TAbstract(rightRef, right)] if (sameType(leftRef.get(), rightRef.get())):
				pairs(left, right);
			case [TAbstract(leftRef, [inner]), _] if (isNullAbstract(leftRef.get())):
				matchTypes(inner, used, pos);
			case [_, TAbstract(rightRef, [inner])] if (isNullAbstract(rightRef.get())):
				matchTypes(declared, inner, pos);
			case [TFun(leftArgs, leftRet), TFun(rightArgs, rightRet)]:
				pairs([for (arg in leftArgs) arg.t], [for (arg in rightArgs) arg.t]);
				matchTypes(leftRet, rightRet, pos);
			case [TAnonymous(left), TAnonymous(right)]:
				var rightFields = right.get().fields;
				for (field in left.get().fields) {
					var other = Lambda.find(rightFields, candidate -> candidate.name == field.name);
					if (other != null)
						matchTypes(field.type, other.type, pos);
				}
			case _:
		}
	}

	static function sameType(left:BaseType, right:BaseType):Bool
		return left.name == right.name && left.module == right.module && left.pack.join(".") == right.pack.join(".");

	/** `Map<String, T>` is a `StringMap<T>`, and needs of `T` what that class needs. **/
	function collectMap(type:Type, pos:Position):Void {
		switch (type) {
			case TAbstract(_.get() => map, params) if (map.meta.has(":multiType") && openParameters(params[0]).length == 0 && openParameters(type).length > 0):
				switch (OpenMapValue.follow(type)) {
					case TInst(classRef, arguments): addUses(classRef.get().params, arguments, pos);
					case _:
				}
			case _:
		}
	}

	/** The parameters `T` with a `Null<T>` inside a type argument, with the place that shows it. **/
	final nested:Map<String, String> = [];

	/** Records `T` for each `Null<T>` in `arguments`, the type arguments of a class or an enum. **/
	function addNested(arguments:Array<Type>, pos:Position):Void {
		for (argument in arguments) {
			var parameter = nullableParameter(argument);
			if (parameter != null && !nested.exists(parameterId(parameter)))
				nested.set(parameterId(parameter), haxe.macro.PositionTools.toLocation(pos).file.toString());
		}
	}

	/** Records `T` for each `Null<T>` in the function type `type`, or in the functions of a record. **/
	function addNestedSignature(type:Type, pos:Position):Void
		switch (type) {
			case TFun(args, ret): addNested([for (arg in args) arg.t].concat([ret]), pos);
			case TAnonymous(anonymous):
				for (field in anonymous.get().fields)
					switch (TypeTools.follow(field.type)) {
						case signature = TFun(_, _): addNestedSignature(signature, pos);
						case _:
					}
			case _:
		}

	/** Records the type arguments of every generic class mentioned in `type`. **/
	function collectType(type:Null<Type>, pos:Position):Void {
		switch (type) {
			case null | TDynamic(_):
			case TMono(ref):
				collectType(ref.get(), pos);
			case TLazy(force):
				collectType(force(), pos);
			case TType(_, params):
				// The arguments are visited where they are written; the body can mention a recursive type.
				for (param in params)
					collectType(param, pos);
				var target = TypeTools.follow(type, true);
				if (target.match(TInst(_, _)))
					collectType(target, pos);
				addNested(params, pos);
				addNestedSignature(target, pos);
				collectMap(target, pos);
			case TInst(classRef, params):
				if (params.length > 0) {
					addStated(classRef.get().params, classRef.get().meta, pos);
					addUses(classRef.get().params, params, pos);
					addNested(params, pos);
					for (param in params)
						collectType(param, pos);
				}
			case TEnum(enumRef, params):
				// `Tree<T>` needs of `T` what the objects inside its constructor arguments need.
				addUses(enumRef.get().params, params, pos);
				addNested(params, pos);
				for (param in params)
					collectType(param, pos);
			case TAbstract(abstractRef, params):
				if (params.length > 0) {
					addUses(abstractRef.get().params, params, pos);
					if (!isNullAbstract(abstractRef.get()))
						addNested(params, pos);
					for (param in params)
						collectType(param, pos);
					collectMap(type, pos);
				}
			case TFun(args, ret):
				for (arg in args)
					collectType(arg.t, pos);
				collectType(ret, pos);
				addNestedSignature(type, pos);
			case TAnonymous(anonymous):
				for (field in anonymous.get().fields)
					collectType(field.type, pos);
		}
	}

	function collectModuleType(moduleType:ModuleType):Void {
		switch (moduleType) {
			case TClassDecl(classRef):
				var classType = classRef.get();
				var implementation = switch (classType.kind) {
					case KAbstractImpl(abstractRef):
						addOwner(abstractRef.get().params, abstractRef.get().name, null, abstractRef.get().pos);
						true;
					case _: false;
				};
				// An abstract's implementation class cannot always be found by its key; elimination empties it.
				if (classType.isExtern || (!implementation && !isKept(classType)))
					return;
				collectClass(classType);
			case TEnumDecl(enumRef):
				var enumType = enumRef.get();
				addOwner(enumType.params, enumType.name, enumType.meta, enumType.pos);
				for (constructor in enumType.constructs)
					collectType(constructor.type, constructor.pos);
			case TAbstract(_) | TTypeDecl(_):
		}
	}

	function collectClass(classType:ClassType):Void {
		addOwner(classType.params, classType.name, classType.meta, classType.pos, !classType.meta.has(":rustGeneric"));
		if (!usesOnly && classType.params.length > 0 && Lambda.exists(classType.fields.get(), field -> isOpenArray(field.type)))
			hasOpenArrayField = true;
		if (classType.superClass != null)
			collectType(TInst(classType.superClass.t, classType.superClass.params), classType.pos);
		for (parent in classType.interfaces)
			collectType(TInst(parent.t, parent.params), classType.pos);
		for (field in TypedClassExecutableFields.collect(classType)) {
			if (field.params.length > 0) {
				if (field.meta.has(":generic"))
					continue;
				addOwner(field.params, classType.name + "." + field.name, field.meta, field.pos);
				for (inherited in inheritedMethods(classType, field.name)) {
					addUses(field.params, [for (parameter in inherited.params) parameter.t], field.pos);
					addUses(inherited.params, [for (parameter in field.params) parameter.t], field.pos);
				}
			}
			collectType(field.type, field.pos);
			var body = reflaxe.rust.TypedFieldBodies.read(classType, field);
			if (body != null)
				collectExpr(body);
		}
	}

	/** The methods named `name` that a method of `classType` overrides or implements. **/
	static function inheritedMethods(classType:ClassType, name:String):Array<ClassField> {
		var found:Array<ClassField> = [];
		function visit(parent:ClassType):Void {
			for (field in parent.fields.get())
				if (field.name == name)
					found.push(field);
			visitParents(parent, visit);
		}
		visitParents(classType, visit);
		return found;
	}

	static function visitParents(classType:ClassType, visit:ClassType->Void):Void {
		if (classType.superClass != null)
			visit(classType.superClass.t.get());
		for (parent in classType.interfaces)
			visit(parent.t.get());
	}

	/** Whether Haxe never found out what `type` is, as for the `T` of a lone `None`. **/
	public static function isUnknown(type:Type):Bool {
		return switch (type) {
			case TMono(ref): ref.get() == null || isUnknown(ref.get());
			case TLazy(force): isUnknown(force());
			case _: false;
		};
	}

	/** Parameters of enum values such as `Z` whose type nothing says. Rust gets an untyped value there. **/
	final unknownUses:Array<GenericUse> = [];

	function collectExpr(expr:TypedExpr):Void {
		switch (TypeTools.follow(expr.t)) {
			case TInst(_, params): addNested(params, expr.pos);
			case _:
		}
		switch (expr.expr) {
			case TField(_, FStatic(_, fieldRef)):
				addStated(fieldRef.get().params, fieldRef.get().meta, expr.pos);
				matchTypes(fieldRef.get().type, expr.t, expr.pos);
			case TField(_, FInstance(classRef, params, fieldRef)):
				addStated(classRef.get().params, classRef.get().meta, expr.pos);
				addStated(fieldRef.get().params, fieldRef.get().meta, expr.pos);
				addUses(classRef.get().params, params, expr.pos);
				matchTypes(fieldRef.get().type, expr.t, expr.pos);
			case TField(_, FClosure(owner, fieldRef)):
				if (owner != null)
					addUses(owner.c.get().params, owner.params, expr.pos);
				matchTypes(fieldRef.get().type, expr.t, expr.pos);
			// `"" + Two([item])` makes an enum value that no variable or parameter names.
			case TField(_, FEnum(enumRef, _)):
				switch (TypeTools.follow(expr.t)) {
					case TEnum(_, params) | TFun(_, TypeTools.follow(_) => TEnum(_, params)):
						var own = enumRef.get().params;
						addUses(own, [for (index => param in params) isUnknown(param) ? own[index].t : param], expr.pos);
						for (index => param in params)
							if (isUnknown(param))
								unknownUses.push({parameter: parameterId(openParameter(own[index].t)), argument: TDynamic(null), pos: expr.pos, optional: false, creates: false});
					case _:
				}
			case TNew(classRef, params, _):
				addStated(classRef.get().params, classRef.get().meta, expr.pos);
				addUses(classRef.get().params, params, expr.pos, true);
				if (params.length > 0) {
					var key = RustStructPolicy.classKey(classRef.get());
					if (!created.exists(key))
						created.set(key, []);
					created.get(key).push(params);
				}
				for (param in params)
					collectType(param, expr.pos);
			case TVar(variable, _):
				collectType(variable.t, expr.pos);
			case TFunction(fn):
				for (arg in fn.args)
					collectType(arg.v.t, expr.pos);
				collectType(fn.t, expr.pos);
			case _:
		}
		expr.iter(collectExpr);
	}

	/** Whether `type` is an array, or an abstract over one, whose elements hxrt cannot print by itself: it knows only plain values and strings. **/
	static function needsElementText(type:Type):Bool {
		return switch (Context.followWithAbstracts(withoutNull(type))) {
			case TInst(_.get() => {name: "Array", pack: []}, [element]):
				// `follow` would remove the `Null`, and hxrt does not know an `Array<Option<i32>>`.
				isWrittenNull(element)
				|| !Context.followWithAbstracts(element).match(TDynamic(_) | TAbstract(_, []) | TInst(_.get() => {name: "String", pack: []}, _));
			case _: false;
		};
	}

	function solve(seeds:Array<GenericNeedSeed>):GenericNeeds {
		seeds = seeds.concat(recordConstraintSeeds());
		var pending:Array<String> = [];
		// The parameters whose own values are converted, not only as elements of an array.
		var converted:Map<String, Bool> = [];
		var openArrays = false;
		// `HxNullable::Null` is one type for the whole program, so it promises what any parameter with that need asks.
		var askedOfNested = 0;
		function add(id:String, added:Int, place:String):Void {
			// A parameter of code that is not emitted, such as a `@:generic` template, has no owner here.
			if (!owners.exists(id))
				return;
			var newlyConverted = added & GenericNeed.Box != 0 && !converted.exists(id);
			if (newlyConverted)
				converted.set(id, true);
			if (added & GenericNeed.Element != 0) {
				added &= ~(GenericNeed.Element : Int);
				if (declaredNeeds(owners.get(id)) == null) {
					added |= GenericNeed.Box;
					openArrays = true;
				}
			}
			var before = needs.exists(id) ? needs.get(id) : 0;
			if (before | added == before && !newlyConverted)
				return;
			needs.set(id, before | added);
			if (!places.exists(id))
				places.set(id, place);
			pending.push(id);
			var asked = needs.get(id) & (CONVERTED | GenericNeed.Read | GenericNeed.Call | GenericNeed.Text | GenericNeed.Eq);
			if (needs.get(id) & GenericNeed.Nested != 0 && askedOfNested | asked != askedOfNested) {
				askedOfNested |= asked;
				for (other in ownerOrder)
					if (other != id && needs.exists(other) && needs.get(other) & GenericNeed.Nested != 0)
						pending.push(other);
			}
		}
		// The parameters whose `Start` need comes from code that makes an object, not only from their class's fields.
		var startsInside:Map<String, Bool> = [];
		for (id in ownerOrder) {
			if (isNumberParameter(owners.get(id).parameter))
				add(id, GenericNeed.Number, "");
		}
		var holdsNull:Map<String, Bool> = Lambda.exists(seeds, seed -> seed.needs == GenericNeed.Null || seed.needs == GenericNeed.NullValue) ? parametersGiven(hasNull) : [];
		var otherNull:Map<String, Bool> = nested.iterator().hasNext() ? parametersGiven((type, pos) -> hasNull(type, pos) || ownNullable(type, pos)) : [];
		for (id => place in nested) {
			var owner = owners.get(id);
			if (owner != null && otherNull.exists(id) && declaredNeeds(owner) == null)
				add(id, GenericNeed.Nested, place);
		}
		var untypedCalls = Lambda.exists(seeds, seed -> seed.parameter == UNTYPED_CALL);
		for (seed in seeds) {
			var needed = seed.needs;
			// An enum value boxes without text and equality when the author's own bounds do not promise both,
			// as it did before the compiler could ask for them. Its other needs stay required.
			var owner = owners.get(seed.parameter);
			var declared = owner == null ? null : declaredNeeds(owner);
			// Without the bound a value moves, as the author's own Rust bounds then say.
			if (needed == GenericNeed.Clone) {
				if (declared == null || declared & needed == needed)
					add(seed.parameter, needed, seed.place);
				continue;
			}
			if (needed == GenericNeed.Null || needed == GenericNeed.NullValue) {
				if (holdsNull.exists(seed.parameter) && (declared == null || declared & needed == needed))
					add(seed.parameter, needed, seed.place);
				continue;
			}
			if (needed & GenericNeed.Start != 0) {
				// With `NullValue`, the code itself makes such a value (`new Vector<T>(n)`), not only a field.
				if (needed & GenericNeed.NullValue != 0)
					startsInside.set(seed.parameter, true);
				if (declared == null || declared & GenericNeed.NullValue != 0)
					add(seed.parameter, (GenericNeed.Start : Int) | GenericNeed.NullValue, seed.place);
				continue;
			}
			if (needed == GenericNeed.Eq) {
				add(seed.parameter, needed, seed.place);
				continue;
			}
			if (seed.textOnly && declared != null && declared & needed & ~(GenericNeed.Element : Int) != needed & ~(GenericNeed.Element : Int))
				continue;
			if (needed & GenericNeed.Write != 0) {
				needed &= ~(GenericNeed.Write : Int);
				var converts = (GenericNeed.Box : Int) | GenericNeed.Call;
				if (declared == null || declared & converts == converts)
					needed |= converts;
			} else if (needed & GenericNeed.Call != 0) {
				// Such a function cannot be called untyped when the author's own bounds leave the conversion out.
				needed &= ~(GenericNeed.Call : Int);
				var converts = (GenericNeed.Box : Int) | GenericNeed.Call;
				if (untypedCalls && (declared == null || declared & converts == converts))
					needed |= converts;
			}
			var enumNeeds = (GenericNeed.Text : Int) | GenericNeed.Eq;
			if (declared != null && declared & enumNeeds != enumNeeds)
				needed &= ~enumNeeds;
			add(seed.parameter, needed, seed.place);
		}
		function propagate():Void {
			while (pending.length > 0) {
				var id = pending.shift();
				var found = usesByParameter.get(id);
				var passed = needs.get(id);
				if (passed & GenericNeed.Box != 0 && !converted.exists(id))
					passed = passed & ~(GenericNeed.Box : Int) | GenericNeed.Element;
				if (found != null)
					for (use in found) {
						var given = use.creates || startsInside.exists(id) ? passed : passed & ~(GenericNeed.Start : Int);
						// `HxNullable` for `Array<K>` asks that `K` can be stored anywhere, and what its `Null` promises.
						if (given & GenericNeed.Nested != 0 && openParameter(use.argument) == null)
							given |= GenericNeed.Own | askedOfNested;
						spread(use.argument, given, (parameter, needed) -> {
							var target = parameterId(parameter);
							add(target, needed, places.get(id));
							if (needed & GenericNeed.Start != 0 && needs.exists(target) && needs.get(target) & GenericNeed.Start != 0 && !startsInside.exists(target)) {
								startsInside.set(target, true);
								pending.push(target);
							}
						}, true);
					}
			}
		}
		propagate();

		var boxArguments:Array<GenericBoxArgument> = [];
		var nullArguments:Array<GenericBoxArgument> = [];
		var nullValueArguments:Array<GenericBoxArgument> = [];
		var startArguments:Array<GenericBoxArgument> = [];
		var nestedArguments:Array<GenericBoxArgument> = [];
		var failures:Array<GenericNeedFailure> = [];
		var structs:Array<{classes:Array<ClassType>, pos:Position}> = [];
		var nestedBoxes = Lambda.exists(needs, need -> need & GenericNeed.Nested != 0
			&& need & ((GenericNeed.Box : Int) | GenericNeed.Read | GenericNeed.Call) != 0);
		// Rust checks `HxNullable` for the untyped value too. The other needs are met without it.
		var known = uses.concat(unknownUses.filter(use -> needs.exists(use.parameter) && needs.get(use.parameter) & GenericNeed.Nested != 0));
		for (use in known) {
			if (!needs.exists(use.parameter) || openParameter(use.argument) != null)
				continue;
			if (needs.get(use.parameter) & GenericNeed.Null != 0)
				nullArguments.push({type: use.argument, pos: use.pos, place: places.get(use.parameter)});
			if (needs.get(use.parameter) & GenericNeed.NullValue != 0)
				nullValueArguments.push({type: use.argument, pos: use.pos, place: places.get(use.parameter)});
			if (needs.get(use.parameter) & GenericNeed.Nested != 0) {
				nestedArguments.push({type: use.argument, pos: use.pos, place: places.get(use.parameter)});
				// `HxNullable::Null` has the bounds of every parameter with the need, so each of its types needs them.
				for (type in [use.argument, nullOf(use.argument)]) {
					var entry:GenericBoxArgument = {type: type, pos: use.pos, place: places.get(use.parameter)};
					nullArguments.push(entry);
					nullValueArguments.push(entry);
					if (nestedBoxes)
						boxArguments.push(entry);
				}
			}
			if (needs.get(use.parameter) & GenericNeed.Start != 0 && (use.creates || startsInside.exists(use.parameter))) {
				startArguments.push({type: use.argument, pos: use.pos, place: places.get(use.parameter)});
				// A plain struct has no null to start with, so its class stays a shared one.
				var held = RustStructPolicy.mentionedStructClasses(use.argument);
				if (held.length > 0 && !Lambda.exists(held, RustStructPolicy.isExplicitRustStruct)) {
					structs.push({classes: held, pos: use.pos});
					continue;
				}
			}
			// Copying and null values ask nothing of a closed type that this analysis could reject.
			var needed = needs.get(use.parameter) & ~((GenericNeed.Clone : Int) | GenericNeed.ValueOnly);
			if (needed == 0)
				continue;
			var owner = owners.get(use.parameter);
			var place = places.get(use.parameter);
			var structClasses = RustStructPolicy.mentionedStructClasses(use.argument);
			if (use.optional && argumentProblem(use.argument, needed, use.pos) != null)
				continue;
			if (structClasses.length > 0 && !Lambda.exists(structClasses, RustStructPolicy.isExplicitRustStruct)) {
				structs.push({classes: structClasses, pos: use.pos});
				continue;
			}
			if (needed == GenericNeed.Eq) {
				// Every other type compares as it does outside generic code, without being stored.
				if (structClasses.length > 0)
					failures.push({
						message: "`" + TypeTools.toString(use.argument) + "` cannot be the type parameter `" + owner.parameter.name + "` of `" + owner.owner
						+ "`, because two values of `" + owner.parameter.name + "` are compared at " + place
						+ ": a copy of a `@:rustStruct` value has no identity to compare",
						pos: use.pos
					});
				continue;
			}
			var problem = structClasses.length > 0 ? "each copy of a `@:rustStruct` value would become a separate runtime object with its own identity" : argumentProblem(use.argument,
				needed, use.pos);
			var asElement = !converted.exists(use.parameter);
			if (problem != null && !(asElement && structClasses.length == 0 && argumentProblem(use.argument, needed & ~(GenericNeed.Box : Int), use.pos) == null)) {
				failures.push({
					message: "`" + TypeTools.toString(use.argument) + "` cannot be the type parameter `" + owner.parameter.name + "` of `" + owner.owner
					+ "`, because a value of `" + owner.parameter.name + "` is stored as Dynamic at " + place + ": " + problem, // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary
					pos: use.pos
				});
				continue;
			}
			if (needed & GenericNeed.Box != 0)
				boxArguments.push({type: use.argument, pos: use.pos, place: place, asElement: asElement});
		}
		// The checks above are about conversions to untyped values. A stated bound converts nothing: rustc checks
		// the closed types, and the open ones repeat the bound here.
		for (id => needed in stated)
			for (use in (usesByParameter.exists(id) ? usesByParameter.get(id) : []))
				if (needed != 0)
					spread(use.argument, cast needed, (parameter, asked) -> add(parameterId(parameter), asked, places.exists(id) ? places.get(id) : ""), true);
		propagate();
		var solved = new GenericNeeds(needs, places, [for (id in ownerOrder) if (needs.exists(id)) owners.get(id)], boxArguments, nullArguments, failures, structs);
		solved.untypedCalls = untypedCalls;
		solved.openArrays = openArrays || hasOpenArrayField && solved.needsBoxing()
			|| Lambda.exists(boxArguments, argument -> needsElementText(argument.type));
		solved.nullValueArguments = nullValueArguments;
		solved.startArguments = startArguments;
		solved.nestedArguments = nestedArguments;
		solved.given = [for (id => list in usesByParameter) id => [for (use in list) use.argument]];
		solved.created = created;
		addConstraints(solved);
		return solved;
	}

	/**
		Finds what each parameter with the `As` need converts to: its own constraints, and those of a parameter it is
		given for. In `function pass<T:Loud>(v:T) call(v)` with `call<U:Ping>`, `T` must also convert to `Ping`.
	**/
	function addConstraints(solved:GenericNeeds):Void {
		for (id => needed in needs)
			if (needed & GenericNeed.As != 0 && owners.exists(id))
				solved.constraints.set(id, constraintsOf(owners.get(id).parameter));
		var changed = true;
		while (changed) {
			changed = false;
			for (use in uses) {
				var open = openParameter(use.argument);
				var given = open == null ? null : solved.constraints.get(parameterId(open));
				var wanted = solved.constraints.get(use.parameter);
				if (given == null || wanted == null)
					continue;
				for (constraint in wanted) {
					// One that mentions a parameter names the callee's own; the same constraint on `open` covers it.
					if (RepresentationTypeAnalyzer.containsTypeParameter(constraint)
						|| Lambda.exists(given, own -> TypeTools.toString(own) == TypeTools.toString(constraint)))
						continue;
					given.push(constraint);
					changed = true;
				}
			}
		}
		for (use in uses)
			if (solved.constraints.exists(use.parameter) && openParameter(use.argument) == null)
				for (constraint in solved.constraints.get(use.parameter))
					solved.constraintArguments.push({type: use.argument, pos: use.pos, constraint: constraint});
		for (argument in solved.constraintArguments)
			for (field in viewedFieldsOf(argument.type, argument.constraint)) {
				solved.viewedFields.set(field.name, true);
				// The object gives such a field as an untyped value, which must not hold a copied value struct.
				var held = RustStructPolicy.mentionedStructClasses(field.type);
				if (Lambda.exists(held, RustStructPolicy.isExplicitRustStruct))
					solved.failures.push({
						message: "the field `" + field.name + "` of `" + TypeTools.toString(argument.type)
						+ "` holds a `@:rustStruct` value, so it cannot be read through the constraint `" + TypeTools.toString(argument.constraint) + "`",
						pos: argument.pos
					});
				else if (held.length > 0)
					solved.structs.push({classes: held, pos: argument.pos});
			}
	}

	/** The variables that `constraint` reads in an object of the type `argument`, with the types that the object gives them. **/
	static function viewedFieldsOf(argument:Type, constraint:Type):Array<{name:String, type:Type}> {
		var record = switch (TypeTools.follow(constraint)) {
			case TAnonymous(anonymous): anonymous.get();
			case _: return [];
		};
		var given = OpenMapValue.follow(withoutNull(argument));
		if (given.match(TAnonymous(_)))
			return [];
		return [
			for (wanted in record.fields)
				if (RepresentationTypeAnalyzer.readsVariable(given, wanted)) {
					var type = wanted.type;
					switch (given) {
						case TInst(classRef, arguments):
							var owner = classRef.get();
							while (owner != null) {
								var found = Lambda.find(owner.fields.get(), field -> field.name == wanted.name);
								if (found != null) {
									type = TypeTools.applyTypeParameters(found.type, owner.params, arguments);
									break;
								}
								var parent = owner.superClass;
								if (parent != null)
									arguments = [for (type in parent.params) TypeTools.applyTypeParameters(type, owner.params, arguments)];
								owner = parent == null ? null : parent.t.get();
							}
						case _:
					}
					{name: wanted.name, type: type};
				}
		];
	}

	/**
		What a generic object asks of its own type parameters when a record constraint reads its fields.

		`function first<T:{value:Int}>(items:Array<T>)` can get a list of `Box<Int>`. `Box<V>` then gives `value` as an
		untyped value, and converts one back to write it.
	**/
	function recordConstraintSeeds():Array<GenericNeedSeed> {
		var seeds:Array<GenericNeedSeed> = [];
		for (use in uses) {
			var owner = owners.get(use.parameter);
			if (owner == null)
				continue;
			switch (OpenMapValue.follow(withoutNull(use.argument))) {
				case TInst(classRef, arguments) if (arguments.length > 0 && !classRef.get().isExtern):
					var own = TInst(classRef, [for (parameter in classRef.get().params) parameter.t]);
					for (constraint in constraintsOf(owner.parameter))
						for (field in viewedFieldsOf(own, constraint))
							seeds = seeds.concat(needSeedsOf(field.type, cast((GenericNeed.Box : Int) | GenericNeed.Write), use.pos));
				case _:
			}
		}
		return seeds;
	}

	/**
		The type parameters that some use gives a type that `matches`, directly or through another parameter.

		With `hasNull`, these are the ones that can get a null of their own. Any other `Null<T>` is null only when it
		holds no value, and plain `is_none()` answers a null test.
	**/
	function parametersGiven(matches:(Type, Position) -> Bool):Map<String, Bool> {
		var found:Map<String, Bool> = [];
		var changed = true;
		while (changed) {
			changed = false;
			for (use in uses) {
				if (found.exists(use.parameter))
					continue;
				var open = openParameter(use.argument);
				if (open == null ? matches(closed(use.argument), use.pos) : found.exists(parameterId(open))) {
					found.set(use.parameter, true);
					changed = true;
				}
			}
		}
		return found;
	}

	public static function withoutNull(type:Type):Type {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, [inner]) if (isNullAbstract(abstractRef.get())): withoutNull(inner);
			case followed: followed;
		};
	}

	/** Why an argument that is not itself a type parameter cannot satisfy `needed`, or null when it can. **/
	function argumentProblem(argument:Type, needed:Int, pos:Position):Null<String> {
		var closedArgument = closed(argument);
		var problem = typeProblem(closedArgument);
		if (problem != null)
			return problem;
		function textProblem(type:Type):Null<String> {
			return hasHaxeText(type, pos) ? null : "a boxed enum value prints its arguments, and `" + TypeTools.toString(type)
				+ "` has no Haxe text in generated Rust";
		}
		if (needed & GenericNeed.Text != 0)
			return textProblem(closedArgument);
		if (needed & GenericNeed.Box != 0)
			switch (OpenMapValue.follow(withoutNull(closedArgument))) {
				case TEnum(_, params):
					for (param in params) {
						var inner = textProblem(param);
						if (inner != null)
							return inner;
					}
				case _:
			}
		return null;
	}
}
#end
