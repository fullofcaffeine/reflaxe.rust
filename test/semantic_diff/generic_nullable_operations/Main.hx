class P { public var n:Int; public function new(n:Int) this.n = n; public function toString() return "P" + n; }
class Q extends P { public function new(n:Int) super(n); override public function toString() return "Q" + n; }
interface I { function id():Int; }
class J implements I { public function new() {} public function id() return 7; public function toString() return "J"; }
enum Color { Red; Rgb(r:Int); }
enum abstract Lvl(Int) { var Lo = 1; var Hi = 2; }
typedef Rec = { a:Int, ?b:String };
class G {
	public static function tx<T>(v:Null<T>):String return v == null ? "null" : Std.string(v);
	public static function o01<T>(a:Array<Null<T>>, x:T):String { a.unshift(x); a.insert(1, null); return "" + a.length; }
	public static function o02<T>(a:Array<Null<T>>, x:T):String return "" + a.indexOf(x) + a.indexOf(null) + a.contains(null) + a.lastIndexOf(x);
	public static function o03<T>(a:Array<Null<T>>, x:T):String { var c = a.copy(); c.reverse(); return "" + (c[c.length - 1] == x) + (c != a); }
	public static function o04<T>(a:Array<Null<T>>, x:T):String { var s = a.slice(0, 2); return "" + s.length + (s[1] == null); }
	public static function o05<T>(a:Array<Null<T>>, x:T):String { var cc = a.concat([x, null]); return "" + cc.length; }
	public static function o06<T>(a:Array<Null<T>>, x:T):String { var sp = a.splice(0, 1); a.unshift(x); return "" + sp.length + (sp[0] == x); }
	public static function o07<T>(a:Array<Null<T>>, x:T):String { var sh:Null<T> = a.shift(); a.unshift(sh); return tx(sh); }
	public static function o08<T>(a:Array<Null<T>>, x:T):String { var r = "" + a.remove(null); a.push(null); return r; }
	public static function o09<T>(a:Array<Null<T>>, x:T):String { var f = a.filter(v -> v != null); return "" + f.length; }
	public static function o10<T>(a:Array<Null<T>>, x:T):String { var m = a.map(v -> v == null ? "_" : "v"); return m.join(""); }
	public static function o11<T>(a:Array<Null<T>>, x:T):String { var o = ""; for (i => v in a) if (v == null) o += "n" + i; return o; }
	public static function o12<T>(a:Array<Null<T>>, x:T):String { var o = ""; var it = a.iterator(); while (it.hasNext()) { var v:Null<T> = it.next(); if (v == null) o += "N"; } return o; }
	public static function o14<T>(a:Array<Null<T>>, x:T):String return "" + Lambda.count(a, v -> v == null) + Lambda.exists(a, v -> v == x);
	public static function o16<T>(a:Array<Null<T>>, x:T):String { var fnd:Null<T> = Lambda.find(a, v -> v != null); return tx(fnd); }
	public static function o20<T>(a:Array<Null<T>>, x:T):String { var v:Null<T> = a[0]; a[0] = null; var r = tx(v) + tx(a[0]); a[0] = v; return r; }
	public static function o21<T>(a:Array<Null<T>>, x:T):String { var v:Null<T> = a.pop(); a.push(v); return tx(v); }
	public static function o23<T>(a:Array<Null<T>>, x:T):String { var b = [for (i in a) i == null ? x : i]; return "" + b.length + tx(b[0]); }
	public static function o24<T>(a:Array<Null<T>>, x:T):String { var b = [for (i in a) if (i != null) i]; return "" + b.length; }
	public static function o25<T>(a:Array<Null<T>>, x:T):String { a[a.length - 1] ??= x; var v = a[1] ?? x; var r = tx(v) + tx(a[a.length - 1]); a[a.length - 1] = null; return r; }
	public static function o26<T>(a:Array<Null<T>>, x:T):String return switch a[1] { case null: "null"; case v: "v" + tx(v); }
	public static function o29<T>(a:Array<Null<T>>, x:T):String { var b = a; b.push(null); var r = "" + (b == a) + a.length; a.pop(); return r; }
	public static function o30<T>(a:Array<Null<T>>, x:T):String { var c = a.copy(); c.sort((p, q) -> p == null ? (q == null ? 0 : -1) : (q == null ? 1 : 0)); return "" + (c[0] == null); }
	public static function o33<T>(a:Array<Null<T>>, x:T):String { var d:Dynamic = a; var back:Array<Null<T>> = cast d; back.push(null); var r = "" + a.length; a.pop(); return r; } // dynamic-usage-guard: allow test passes the array through an untyped value
	public static function o35<T>(a:Array<Null<T>>, x:T):String { var fs:Array<Void->Null<T>> = [() -> a[0], () -> null, () -> x]; return [for (f in fs) tx(f())].join(""); }
	public static function o37<T>(a:Array<Null<T>>, x:T):String { var m = new Map<String, Array<Null<T>>>(); m.set("k", a); return "" + m.get("k").length + (m.get("k") == a); }
	public static function o38<T>(a:Array<Null<T>>, x:T):String { var b = [a, [null]]; return "" + b[1].length + (b[0] == a) + (b[1][0] == null); }
	public static function o39<T>(a:Array<Null<T>>, x:T):String { var r = { v: a, n: (null : Null<T>) }; return "" + r.v.length + (r.n == null) + (r.v == a); }
	public static function o46<T>(a:Array<Null<T>>, x:T):String { var t = a[0]; a[0] = a[1]; a[1] = t; var r = tx(a[1]); a[1] = a[0]; a[0] = t; return r; }
	public static function o49<T>(a:Array<Null<T>>, x:T):Array<Null<T>> return a;
	public static function o50<T>(a:Array<Null<T>>, x:T):Array<Array<Null<T>>> return [a, a.copy()];
	public static function o51<T>(a:Array<Null<T>>, x:T):Void->Array<Null<T>> return () -> a;
	public static function o52<T>(a:Array<Null<T>>, x:T):{arr:Array<Null<T>>, first:Null<T>} return {arr: a, first: a[0]};
	public static function o53<T>(a:Array<Null<T>>, f:Null<T>->String):String return [for (v in a) f(v)].join("");
	public static function o54<T>(a:Array<Null<T>>, f:(Null<T>, Int)->Null<T>):String { for (i in 0...a.length) a[i] = f(a[i], i); return "" + a.length; }
	public static function run<T>(a:Array<Null<T>>, x:T):String return [o01(a, x), o02(a, x), o03(a, x), o04(a, x), o05(a, x), o06(a, x), o07(a, x), o08(a, x), o09(a, x), o10(a, x), o11(a, x), o12(a, x), o14(a, x), o16(a, x), o20(a, x), o21(a, x), o23(a, x), o24(a, x), o25(a, x), o26(a, x), o29(a, x), o30(a, x), o33(a, x), o35(a, x), o37(a, x), o38(a, x), o39(a, x), o46(a, x)].join(" ");
}
class Main {
	static function main() {
		var s:Array<Null<String>> = ["s", null]; Sys.println(G.run(s, "x")); Sys.println(s);
		Sys.println(G.o49(s, "") == s); Sys.println(G.o50(s, "")[0] == s); Sys.println(G.o51(s, "")() == s); var r = G.o52(s, ""); Sys.println(r.arr == s); Sys.println(r.first);
		Sys.println(G.o53(s, v -> v == null ? "-" : v)); Sys.println(G.o54(s, (v, i) -> i == 0 ? null : (v == null ? "was" + i : v))); Sys.println(s);
		var i:Array<Null<Int>> = [1, null]; Sys.println(G.run(i, 9)); Sys.println(i);
		Sys.println(G.o49(i, 0) == i); Sys.println(G.o50(i, 0)[0] == i); Sys.println(G.o51(i, 0)() == i); var ri = G.o52(i, 0); Sys.println(ri.arr == i); Sys.println(ri.first);
		Sys.println(G.o53(i, v -> v == null ? "-" : "" + v)); Sys.println(G.o54(i, (v, n) -> n == 0 ? null : (v == null ? n : v + 1))); Sys.println(i);
		var p:Array<Null<P>> = [new P(1), null]; Sys.println(G.run(p, new Q(2))); Sys.println(p); Sys.println(G.o49(p, new P(0)) == p); Sys.println(G.o53(p, v -> v == null ? "-" : "" + v.n));
		var f:Array<Null<Float>> = [1.5, null]; Sys.println(G.run(f, 2.5)); Sys.println(f);
		var b:Array<Null<Bool>> = [true, null]; Sys.println(G.run(b, false)); Sys.println(b);
		var aa:Array<Null<Array<Int>>> = [[1], null]; Sys.println(G.run(aa, [2])); Sys.println(aa);
		var c:Array<Null<Color>> = [Red, null]; Sys.println(G.run(c, Rgb(2))); Sys.println(c);
		var l:Array<Null<Lvl>> = [Lo, null]; Sys.println(G.run(l, Hi)); Sys.println(l);
		var ii:Array<Null<I>> = [new J(), null]; Sys.println(G.run(ii, new J())); Sys.println(ii.length);
		var fn:Array<Null<Int->Int>> = [x -> x, null]; Sys.println(G.o10(fn, x -> x)); Sys.println(G.o09(fn, x -> x)); Sys.println(G.o53(fn, g -> g == null ? "-" : "" + g(3)));
		var rc:Array<Null<Rec>> = [{a: 1}, null]; Sys.println(G.o10(rc, {a: 2})); Sys.println(G.o53(rc, g -> g == null ? "-" : "" + g.a)); Sys.println(G.o23(rc, {a: 5, b: "b"}).length);
		var nn:Array<Null<Null<Int>>> = [1, null]; Sys.println(G.o10(nn, 2)); Sys.println(G.o23(nn, 5));
	}
}
