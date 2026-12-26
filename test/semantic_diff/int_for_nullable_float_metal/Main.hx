// Int values for a Null<T> parameter where T is Float (haxe_rust-db1d).
class P<A> { public var a:Null<A>; public function new(a:Null<A>) this.a = a; public function set(v:Null<A>):Void a = v; public function or(?v:A):Null<A> return v == null ? a : v; }
class Main { static function id<T>(v:Null<T>, w:T):Null<T> return v == null ? w : v;
 static function main() { var p = new P<Float>(1); Sys.println(p.a + 0.5); p.set(2); Sys.println(p.a + 0.5); Sys.println(p.or(3) + 0.5); Sys.println(p.or() + 0.5); var i = 4; p.set(i); Sys.println(p.a + 0.5); var n:Null<Int> = 6; p.set(n); Sys.println(p.a + 0.5); p.a = 7; Sys.println(p.a + 0.5); var f:Float = id(null, 8.5); Sys.println(f); p.set(null); Sys.println(p.a == null); } }
