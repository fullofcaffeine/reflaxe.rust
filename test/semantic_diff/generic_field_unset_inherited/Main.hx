interface Src<T> { function next():T; }
class Base<T> { var cur:T; public function new() {} public function read():T return cur; public function write(v:T) cur = v; }
class Early<T> extends Base<T> { public var own:T; public function new(v:T) { super(); own = v; } }
class Ints extends Base<Int> { public function new() super(); }
class Texts extends Base<String> { public function new() { super(); write("t"); } }
class Wrap<T> { var inner:Base<T>; var saved:T = null; public function new() { inner = new Base(); } public function go(v:T):T { saved = inner.read(); inner.write(v); return inner.read(); } }
class Pair<T> { public var a:T; public var b:T; public function new(a:T) { this.a = a; } }
class Node<T> { public var value:T; public var next:Node<T>; public function new(?next:Node<T>) this.next = next; }
class Cnt<T:Float> { public var sum:T; public function new() {} public function put(v:T) sum = v; }
class Lazy<T> { var f:Void->T; var v:T; var ready = false; public function new(f:Void->T) this.f = f; public function get():T { if (!ready) { v = f(); ready = true; } return v; } }
class Main { static function main() {
	var e = new Early("own"); Sys.println(e.own); Sys.println(e.read()); e.write("w"); Sys.println(e.read());
	var i = new Ints(); i.write(4); Sys.println(i.read()); Sys.println(new Texts().read());
	var w = new Wrap<Int>(); Sys.println(w.go(5)); Sys.println(new Wrap<String>().go("z"));
	var p = new Pair("x"); Sys.println(p.a + p.b); p.b = "y"; Sys.println(p.a + p.b);
	var n = new Node<Int>(new Node<Int>()); n.value = 2; n.next.value = 3; Sys.println(n.value * n.next.value);
	var c = new Cnt<Float>(); c.put(1.5); Sys.println(c.sum);
	var calls = 0; var l = new Lazy(() -> { calls++; return [calls]; }); Sys.println(l.get()); Sys.println(l.get()); Sys.println(new Lazy(() -> 7).get());
	var nested = new Base<Base<Int>>(); Sys.println(nested.read() == null); nested.write(i); Sys.println(nested.read().read());
	var m = new Base<Map<String, Int>>(); m.write(["k" => 1]); Sys.println(m.read()["k"]); var a:Base<Any> = new Base<Any>(); Sys.println(a.read()); a.write(3); Sys.println(a.read());
} }
