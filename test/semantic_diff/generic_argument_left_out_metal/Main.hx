// Rust cannot find a type parameter whose only argument is null or left out.
abstract Counter<K:{}>(Array<K>) { public function new(?first:K) { this = []; if (first != null) this.push(first); } public function size() return this.length; }
class Tool { public function new() {} public function count<T>(?v:T, n:Int = 1):Int return v == null ? n : n + 1; public function list<T>(?v:T):Array<T> return v == null ? [] : [v]; }
class Kid extends Tool { override public function count<T>(?v:T, n:Int = 1):Int return 10 * super.count(v, n); }
class Opt<T> { public final v:Null<T>; public function new(?v:T) this.v = v; }
interface Any1 { function any<T>(?v:T):Bool; } class Impl implements Any1 { public function new() {} public function any<T>(?v:T):Bool return v != null; }
class Main { static function none<T>(?a:T, ?b:Array<T>):Int return (a == null ? 0 : 1) + (b == null ? 0 : b.length);
 static function main() { Sys.println(new Counter<String>().size() + new Counter("q").size()); Sys.println(none()); Sys.println(none(null)); Sys.println(none(1)); Sys.println(none(null, ["x"]));
 var t = new Tool(); Sys.println(t.count()); Sys.println(t.count(null, 4)); Sys.println(t.count("a")); var l:Array<Int> = t.list(); Sys.println(l.length); var k:Tool = new Kid(); Sys.println(k.count() + k.count(2) + k.count(null)); var o = new Opt<Int>(); Sys.println(o.v == null); Sys.println(new Opt(3).v); var i:Any1 = new Impl(); Sys.println(i.any()); Sys.println(i.any(1)); } }
