package haxe;

using haxe.Int64;

/**
	haxe.Int64 for the Rust target: a native signed 64-bit integer (haxe_rust-88cu).

	Why
	- Haxe's portable Int64 is an object holding two 32-bit halves. Compiled to Rust that meant a
	  heap allocation and a lock per value and about 221x the time of handwritten `i64` code.
	- Haxe's C++, JVM, C# and HashLink targets already use a native 64-bit integer. This override
	  follows them: an Int64 is a value, so two Int64 with the same bits are equal everywhere,
	  also as `Dynamic` and in `Array.indexOf`/`contains`/`remove`. The interpreter and JS, which
	  emulate Int64 with an object, compare by identity there instead.

	What
	- The public API is upstream's (`make`, `ofInt`, `toInt`, `high`/`low`, operators, `compare`,
	  `ucompare`, `parseString`, `fromFloat`, `divMod`, ...). Arithmetic wraps; shift counts use
	  their low 6 bits; `compare`/`ucompare` guarantee only the sign. An unset Int64 field or array
	  hole is 0, as on the JVM.
	- Not available: Int64 as a `Map` key and `catch (e:haxe.Int64)` (both rejected by the Haxe
	  typer, as on the JVM).

	How
	- The abstract wraps the private `@:coreType __Int64`, which the compiler lowers to `i64`
	  (`toRustType`) and classifies as a scalar (`RepresentationTypeAnalyzer.sourceKind`), so Copy,
	  Dynamic boxing, `Null<Int64>` as `Option<i64>`, and `Std.string` follow the scalar paths.
	- Operators call the extern `Int64Native` (`std/haxe/native/int64_tools.rs`: wrapping ops,
	  `>>>` through `u64`). Zero checks, `toInt` overflow, `fromFloat` range checks, and
	  `Int64Helper.parseString` stay in Haxe so they throw Haxe exceptions; `/`, `%`, `toInt`, and
	  `fromFloat` are inline so a metal `rust_no_hxrt` build reports those throws at the call site.
**/
@:transitive
@:notNull
abstract Int64(__Int64) from __Int64 to __Int64 {
	private inline function new(x:__Int64) this = x;
	public inline function copy():Int64 return new Int64(this);
	public static inline function make(high:Int32, low:Int32):Int64 return new Int64(Int64Native.make(high, low));
	@:from public static inline function ofInt(x:Int):Int64 return new Int64(Int64Native.ofInt(x));
	public static inline function toInt(x:Int64):Int {
		if (x.high != x.low >> 31) throw "Overflow";
		return x.low;
	}
	@:deprecated('haxe.Int64.is() is deprecated. Use haxe.Int64.isInt64() instead')
	inline public static function is(val:Dynamic):Bool return isInt64(val);
	inline public static function isInt64(val:Dynamic):Bool return Int64DynamicNative.isInt64(val);
	@:deprecated("Use high instead")
	public static inline function getHigh(x:Int64):Int32 return x.high;
	@:deprecated("Use low instead")
	public static inline function getLow(x:Int64):Int32 return x.low;
	public static inline function isNeg(x:Int64):Bool return Int64Native.isNeg(x);
	public static inline function isZero(x:Int64):Bool return Int64Native.eq(x, Int64Native.ofInt(0));
	public static inline function compare(a:Int64, b:Int64):Int return Int64Native.compare(a, b);
	public static inline function ucompare(a:Int64, b:Int64):Int return Int64Native.ucompare(a, b);
	public static inline function toStr(x:Int64):String return x.toString();
	public function toString():String return Std.string(this);
	public static inline function parseString(sParam:String):Int64 return Int64Helper.parseString(sParam);
	/**
		Upstream `Int64Helper.fromFloat`, with the same checks and messages, converting natively. Inline, so a
		metal `rust_no_hxrt` build reports the throws at the call site.
	**/
	public static inline function fromFloat(f:Float):Int64 {
		if (Math.isNaN(f) || !Math.isFinite(f))
			throw "Number is NaN or Infinite";
		var noFractions = f - (f % 1);
		// 2^53-1 and -2^53+1 are the largest magnitudes a Float holds exactly.
		if (noFractions > 9007199254740991)
			throw "Conversion overflow";
		if (noFractions < -9007199254740991)
			throw "Conversion underflow";
		return new Int64(Int64Native.ofFloat(noFractions));
	}
	public static function divMod(dividend:Int64, divisor:Int64):{quotient:Int64, modulus:Int64} {
		if (isZero(divisor)) throw "divide by zero";
		return {quotient: new Int64(Int64Native.div(dividend, divisor)), modulus: new Int64(Int64Native.rem(dividend, divisor))};
	}
	@:op(-A) public static inline function neg(x:Int64):Int64 return new Int64(Int64Native.neg(x));
	@:op(++A) private inline function preIncrement():Int64 {
		this = Int64Native.add(this, Int64Native.ofInt(1));
		return cast this;
	}
	@:op(A++) private inline function postIncrement():Int64 {
		var ret = this;
		preIncrement();
		return ret;
	}
	@:op(--A) private inline function preDecrement():Int64 {
		this = Int64Native.sub(this, Int64Native.ofInt(1));
		return cast this;
	}
	@:op(A--) private inline function postDecrement():Int64 {
		var ret = this;
		preDecrement();
		return ret;
	}
	@:op(A / B) public static inline function div(a:Int64, b:Int64):Int64 {
		if (isZero(b)) throw "divide by zero";
		return new Int64(Int64Native.div(a, b));
	}
	@:op(A / B) private static inline function divInt(a:Int64, b:Int):Int64 return div(a, b);
	@:op(A / B) private static inline function intDiv(a:Int, b:Int64):Int return div(a, b).toInt();
	@:op(A % B) public static inline function mod(a:Int64, b:Int64):Int64 {
		if (isZero(b)) throw "divide by zero";
		return new Int64(Int64Native.rem(a, b));
	}
	@:op(A % B) private static inline function modInt(a:Int64, b:Int):Int return mod(a, b).toInt();
	@:op(A % B) private static inline function intMod(a:Int, b:Int64):Int return mod(a, b).toInt();
	@:op(A - B) private static inline function subInt(a:Int64, b:Int):Int64 return sub(a, b);
	@:op(A - B) private static inline function intSub(a:Int, b:Int64):Int64 return sub(a, b);
	@:op(A + B) @:commutative private static inline function addInt(a:Int64, b:Int):Int64 return add(a, b);
	@:op(A * B) @:commutative private static inline function mulInt(a:Int64, b:Int):Int64 return mul(a, b);
	@:op(A == B) public static inline function eq(a:Int64, b:Int64):Bool return Int64Native.eq(a, b);
	@:op(A == B) @:commutative private static inline function eqInt(a:Int64, b:Int):Bool return eq(a, b);
	@:op(A != B) public static inline function neq(a:Int64, b:Int64):Bool return !Int64Native.eq(a, b);
	@:op(A != B) @:commutative private static inline function neqInt(a:Int64, b:Int):Bool return neq(a, b);
	@:op(~A) private static inline function complement(a:Int64):Int64 return new Int64(Int64Native.not(a));
	@:op(A << B) public static inline function shl(a:Int64, b:Int):Int64 return new Int64(Int64Native.shl(a, b));
	@:op(A >> B) public static inline function shr(a:Int64, b:Int):Int64 return new Int64(Int64Native.shr(a, b));
	@:op(A >>> B) public static inline function ushr(a:Int64, b:Int):Int64 return new Int64(Int64Native.ushr(a, b));
	public var high(get, never):Int32;
	private inline function get_high():Int32 return Int64Native.high(this);
	public var low(get, never):Int32;
	private inline function get_low():Int32 return Int64Native.low(this);
	@:op(A + B) public static inline function add(a:Int64, b:Int64):Int64 return new Int64(Int64Native.add(a, b));
	@:op(A - B) public static inline function sub(a:Int64, b:Int64):Int64 return new Int64(Int64Native.sub(a, b));
	@:op(A * B) public static inline function mul(a:Int64, b:Int64):Int64 return new Int64(Int64Native.mul(a, b));
	@:op(A & B) public static inline function and(a:Int64, b:Int64):Int64 return new Int64(Int64Native.and(a, b));
	@:op(A | B) public static inline function or(a:Int64, b:Int64):Int64 return new Int64(Int64Native.or(a, b));
	@:op(A ^ B) public static inline function xor(a:Int64, b:Int64):Int64 return new Int64(Int64Native.xor(a, b));
	@:op(A < B) private static inline function lt(a:Int64, b:Int64):Bool return compare(a, b) < 0;
	@:op(A < B) private static inline function ltInt(a:Int64, b:Int):Bool return lt(a, b);
	@:op(A < B) private static inline function intLt(a:Int, b:Int64):Bool return lt(a, b);
	@:op(A <= B) private static inline function lte(a:Int64, b:Int64):Bool return compare(a, b) <= 0;
	@:op(A <= B) private static inline function lteInt(a:Int64, b:Int):Bool return lte(a, b);
	@:op(A <= B) private static inline function intLte(a:Int, b:Int64):Bool return lte(a, b);
	@:op(A > B) private static inline function gt(a:Int64, b:Int64):Bool return compare(a, b) > 0;
	@:op(A > B) private static inline function gtInt(a:Int64, b:Int):Bool return gt(a, b);
	@:op(A > B) private static inline function intGt(a:Int, b:Int64):Bool return gt(a, b);
	@:op(A >= B) private static inline function gte(a:Int64, b:Int64):Bool return compare(a, b) >= 0;
	@:op(A >= B) private static inline function gteInt(a:Int64, b:Int):Bool return gte(a, b);
	@:op(A >= B) private static inline function intGte(a:Int, b:Int64):Bool return gte(a, b);
}

@:coreType @:notNull private abstract __Int64 {}

@:native("crate::int64_tools::Int64Tools")
@:rustExtraSrc("haxe/native/int64_tools.rs")
private extern class Int64Native {
	public static function make(high:Int, low:Int):__Int64;
	@:native("of_int") public static function ofInt(x:Int):__Int64;
	@:native("of_float") public static function ofFloat(x:Float):__Int64;
	public static function high(a:__Int64):Int;
	public static function low(a:__Int64):Int;
	public static function add(a:__Int64, b:__Int64):__Int64;
	public static function sub(a:__Int64, b:__Int64):__Int64;
	public static function mul(a:__Int64, b:__Int64):__Int64;
	public static function div(a:__Int64, b:__Int64):__Int64;
	public static function rem(a:__Int64, b:__Int64):__Int64;
	public static function neg(a:__Int64):__Int64;
	public static function not(a:__Int64):__Int64;
	public static function and(a:__Int64, b:__Int64):__Int64;
	public static function or(a:__Int64, b:__Int64):__Int64;
	public static function xor(a:__Int64, b:__Int64):__Int64;
	public static function shl(a:__Int64, b:Int):__Int64;
	public static function shr(a:__Int64, b:Int):__Int64;
	public static function ushr(a:__Int64, b:Int):__Int64;
	public static function compare(a:__Int64, b:__Int64):Int;
	public static function ucompare(a:__Int64, b:__Int64):Int;
	public static function eq(a:__Int64, b:__Int64):Bool;
	@:native("is_neg") public static function isNeg(a:__Int64):Bool;
}

@:native("crate::int64_dynamic_tools::Int64DynamicTools")
@:rustExtraSrc("haxe/native/int64_dynamic_tools.rs")
private extern class Int64DynamicNative {
	@:native("is_int64") public static function isInt64(value:Dynamic):Bool;
}
