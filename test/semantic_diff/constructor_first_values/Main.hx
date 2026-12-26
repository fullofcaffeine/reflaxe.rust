// Fields of a new object whose value needs care: a parent without statements, a field set twice, a kept argument.
class Empty { public function new() {} }
class Lazy<T> extends Empty { public var value:T; public function new(make:Void->T) { super(); value = make(); } }
class Taker<T> { public function new(a:T) {} }
class Maker<T> extends Taker<T> { public var p:T; public function new(v:T, make:Void->T) { super(v); p = make(); } }
class Plain { public var n:Int = 4; public function new() {} }
class First<T> extends Plain { public var value:T; public function new(all:Array<T>) { super(); value = all[0]; } }
class Loose { public var d:Dynamic; public function new(x:Int) { d = x; } } // dynamic-usage-guard: allow an untyped parent field that the child sets first
class Tight extends Loose { public var before:String; public function new() { d = "pre"; before = "b"; super(6); } }
class Two<T> extends Empty {
	public var c:T;
	public var r:T;
	public function new(v:T, w:T) { c = v; super(); Sys.println("two"); r = w; }
}

class Main {
	static function main() {
		Sys.println(new Lazy(() -> "made").value);
		Sys.println(new Lazy(() -> [1]).value.length);
		Sys.println(new Maker("arg", () -> "made").p);
		var first = new First(["a", "b"]);
		Sys.println(first.value + first.n);
		var tight = new Tight();
		Sys.println(Std.string(tight.d) + tight.before);
		var two = new Two("c", "r");
		Sys.println(two.c + two.r);
	}
}
