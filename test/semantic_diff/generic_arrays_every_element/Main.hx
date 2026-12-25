// Arrays built in generic code print, are written as JSON and are read untyped, for every kind of element.
enum Shape { Dot; Line(n:Int); }
class Item { final n:Int; public function new(n:Int) this.n = n; public function toString() return "item" + n; }
class Box<T> { public final v:T; public function new(v:T) this.v = v; public function toString() return "Box(" + v + ")"; }
interface Named { function name():String; }
class Dog implements Named { public function new() {} public function name() return "dog"; public function toString() return "Dog"; }
class Main {
	static function untypedInfo(d:Dynamic):String return d.length + ":" + d[0] + ":" + d; // dynamic-usage-guard: allow untyped reads are the subject
	static function show<A>(a:A):String return "" + [a, a] + untypedInfo([a]) + untypedInfo([[a]]);
	static function rows<A>(a:Array<A>):String { var out:Array<Array<A>> = []; for (x in a) out.push([x]); return "" + out; }
	static function boxed<A>(a:A):String return "" + [new Box(a)] + [{v: a}];
	static function maybe<A>(a:A):String { var l:Array<Null<A>> = [a, null]; return "" + l; }
	static function json<A>(a:A):String return haxe.Json.stringify([[a]]);
	static function main() {
		trace(show(1)); trace(show("s")); trace(show(2.5)); trace(show(Line(3))); trace(show(new Item(4)));
		var n:Named = new Dog(); trace(show(n)); trace(show([[7]])); trace(show(new Box("b")));
		trace(rows([1, 2]) + rows(["x"]) + rows([Dot, Line(1)]) + rows([new Item(1)]));
		trace(boxed(1) + boxed("t"));
		trace(maybe(3) + maybe(true));
		trace(json(1) + json("q") + json([2]) + json({k: 1}));
		var f = () -> 1; trace(rows([f]).length > 0);
	}
}
