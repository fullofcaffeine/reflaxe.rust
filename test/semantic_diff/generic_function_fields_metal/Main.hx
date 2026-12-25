// Functions stored in fields whose types name the class's type parameters.
class Holder<T> { public var fn:Null<T->T> = null; public var show:(T, Int)->String; public var make:Void->T; public function new() {}
	public function app(v:T):T return fn == null ? v : fn(v);
	public function text(v:T):String return show == null ? "-" : show(v, 2); }
class Kid extends Holder<String> { public function own() { fn = s -> s + "k"; show = (s, n) -> s + n; } }
class Pair<A, B> { public var there:A->B; public var back:B->A; public var next:Pair<B, A>; public function new() {} }
class Main { static function main() {
	var h = new Holder<String>(); Sys.println(h.app("z") + h.text("a")); h.fn = s -> s + s; h.show = (s, n) -> s + n; h.make = () -> "made"; Sys.println(h.app("z") + h.text("a") + h.make());
	var i = new Holder<Int>(); i.fn = x -> x * 3; i.show = function(v, n) return "" + (v + n); i.make = () -> 8; Sys.println(i.app(5) + i.text(1) + i.make()); i.fn = null; Sys.println(i.app(5));
	var k = new Kid(); k.own(); Sys.println(k.app("q") + k.text("w")); k.fn = s -> "<" + s + ">"; Sys.println(k.app("q"));
	var p = new Pair<Int, String>(); p.there = n -> "#" + n; p.back = s -> s.length; p.next = new Pair(); p.next.there = s -> s.length + 1; Sys.println(p.there(4) + p.back("abc") + p.next.there("ab"));
	var a = new Holder<Array<Int>>(); a.fn = xs -> xs.concat([9]); Sys.println(a.app([1])); var f = a.fn; Sys.println(f([2]));
} }
