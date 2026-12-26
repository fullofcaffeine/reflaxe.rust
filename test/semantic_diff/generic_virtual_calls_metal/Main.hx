interface Node { function map<R>(f:Int->R):Array<R>; function name():String; }
interface Named extends Node { function pick<A, B>(a:A, b:B, first:Bool):Array<String>; }
class Leaf<T> implements Named { final v:T; public function new(v:T) this.v = v; public function map<R>(f:Int->R):Array<R> return [f(1)]; public function name() return "leaf " + v; public function pick<A, B>(a:A, b:B, first:Bool) return [Std.string(v), first ? "" + a : "" + b]; }
class Many implements Node { final l:Array<Node>; public function new(l) this.l = l; public function map<R>(f:Int->R):Array<R> { var r:Array<R> = []; for (n in l) for (x in n.map(f)) r.push(x); return r; } public function name() return "many"; }
class Base { public function new() {} public function same<U>(a:U, b:U):Bool return a == b; public function wrap<U>(v:U, ?n:Int = 2):Array<U> return [for (i in 0...n) v]; public function twice<U>(v:U):Array<U> return wrap(v, 1).concat(wrap(v)); }
class Sub extends Base { public function new() super(); override function same<U>(a:U, b:U):Bool return !super.same(a, b); }
class Low extends Sub { public function new() super(); override function wrap<U>(v:U, ?n:Int = 3):Array<U> return [v].concat(super.wrap(v, n)); }
class Main { static function all<Q>(n:Node, f:Int->Q):Array<Q> return n.map(f);
	static function main() { var n:Node = new Many([new Leaf("a"), new Leaf(2), new Many([new Leaf(1.5)])]); Sys.println(n.map(i -> "x" + i)); Sys.println(n.map(i -> i + 1)); Sys.println(all(n, i -> [i])); var nm:Named = new Leaf(true); Sys.println(nm.pick(1, "s", false)); Sys.println(nm.pick(1.5, [2], true)); Sys.println(nm.map(i -> {a: i})[0].a);
	for (b in [new Base(), new Sub(), new Low()]) { Sys.println(b.same("a", "a")); Sys.println(b.same(1, 2)); Sys.println(b.wrap("q").join("")); Sys.println(b.twice(7)); } var s:Sub = new Low(); Sys.println(s.wrap(false, 1)); } }
