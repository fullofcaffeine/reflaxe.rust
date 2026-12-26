import haxe.Rest; import haxe.extern.EitherType; import haxe.Int64;
@:forward(length, push, iterator) abstract Stack<T>(Array<T>) from Array<T> { public var top(get, set):T; function get_top() return this[this.length - 1]; function set_top(v:T) return this[this.length - 1] = v; @:arrayAccess function at(i:Int):T return this[this.length - 1 - i]; @:op(A >> B) function shift(n:Int):Stack<T> return this.slice(0, this.length - n); @:op(-A) function rev():Stack<T> { var c = this.copy(); c.reverse(); return c; } @:to function text():String return "<" + this.join(" ") + ">"; }
class Vec { public final x:Float; public final y:Float; public inline function new(x, y) { this.x = x; this.y = y; } public static final ZERO = new Vec(0, 0); public function toString() return '($x, $y)'; }
@:using(Main.VecTools) typedef V = Vec;
class VecTools { public static function plus(a:Vec, b:Vec) return new Vec(a.x + b.x, a.y + b.y); public static function sum(v:Array<Vec>):Vec { var s = Vec.ZERO; for (a in v) s = plus(s, a); return s; } }
class Main {
	static function join(sep:String, ...parts:Int):String return parts.toArray().join(sep) + "#" + parts.length;
	static function pass(...r:Int) return join("+", ...r);
	static function size(v:EitherType<String, Array<Int>>):Int return Std.isOfType(v, String) ? (v : String).length : (v : Array<Int>).length;
	static function first<T>(it:Iterable<T>, ?or:T):Null<T> { for (x in it) return x; return or; }
	static function main() {
		var s:Stack<Int> = [1, 2, 3]; s.push(4); s.top += 10; Sys.println((s : String) + s[1] + " " + s.length + " " + ((-(s >> 1)) : String)); for (x in s) Sys.print(x + ";"); Sys.println("");
		var e:Stack<String> = []; e.push("q"); Sys.println(e.top + e.length);
		Sys.println(join("-", 1, 2, 3) + pass() + pass(9, 8)); Sys.println(size("four") + size([1, 2])); Sys.println(first([5, 6]) + " " + first(new List<Int>(), 7) + " " + first([]));
		Sys.println(VecTools.sum([new Vec(1, 2), new Vec(0.5, -1)]) + "");
		var fact:Int -> Int = null; fact = n -> n < 2 ? 1 : n * fact(n - 1); function fib(n:Int):Int return n < 2 ? n : fib(n - 1) + fib(n - 2); Sys.println(fact(12) + " " + fact(13) + " " + fib(15));
		var i = 0; do { i += 3; if (i == 6) continue; if (i > 10) break; } while (i < 100); Sys.println(i); var big = 0x7fffffff; big++; Sys.println(big + " " + (big >>> 28) + " " + (big >> 28) + " " + (-7 % 3) + " " + Std.int(-7 / 2) + " " + (5 & 3 | 8 ^ 1) + " " + ~5);
		var u:UInt = 0xFFFFFFFF; Sys.println(u + " " + (u > 5) + " " + u / 2 + " " + (u >> 4)); var l = Int64.make(1, 5) * 3; Sys.println(Int64.toStr(l) + " " + (l > Int64.ofInt(9)) + " " + Int64.toInt(l & 0xff));
		var n:Null<Bool> = null; var t = n ?? true; n ??= false; Sys.println(t + " " + n); var o:{?a:Int, b:String} = {b: "x"}; o.a ??= 4; Sys.println(o.a + o.b);
		Sys.println(switch ([i, "k", {p: 3, q: [1, 2]}]) { case [12, _, {p: 3, q: [a, b]}] if (a < b): "deep " + (a + b); case [_, s, _]: s; }); var ab = ["a", "b"]; Sys.println(switch (ab) { case []: 0; case ["a"]: 1; case ["a", x]: x.length + 1; case _: 9; });
	}
}
