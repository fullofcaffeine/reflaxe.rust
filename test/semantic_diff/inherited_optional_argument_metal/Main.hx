// Optional parameters that inherited methods fill (haxe_rust-zs8l).
typedef Row = {x:Int};

// Inherited methods that pass a value of the parent's type parameter to an optional parameter.
class Opt<X> {
	public var x:Null<X>;
	public var n:Int;

	public function new(?x:X, n:Int = 7) {
		this.x = x;
		this.n = n;
	}

	public function or(?other:X):Null<X> return other == null ? x : other;
}

class Pair<A, B> {
	public var a:A;
	public var b:B;

	public function new(a:A, b:B) {
		this.a = a;
		this.b = b;
	}

	public function first():Opt<A> return new Opt(a);

	public function second():Opt<B> return new Opt(b, 3);

	public function maybe(there:Bool):Opt<A> {
		var value:Null<A> = there ? a : null;
		return new Opt(value);
	}

	public function given():Null<A> return new Opt<A>().or(a);

	public function local():Opt<A> {
		var copy = a;
		return new Opt(copy);
	}
}

class Rows extends Pair<Row, Array<Row>> {
	public function new() super({x: 1}, [{x: 2}]);
}

class Texts extends Pair<String, Int> {
	public function new() super("s", 4);
}

class Calls extends Pair<Int->Int, Float> {
	public function new() super(v -> v + 1, 1.5);
}

class Kept<K> extends Pair<Array<K>, K> {
	public function new(k:K) super([k], k);
}

class Main {
	static function main() {
		var rows = new Rows();
		var first = rows.first();
		Sys.println(first.x.x + first.n);
		first.x.x = 5;
		Sys.println(rows.a.x);
		Sys.println(rows.second().x[0].x + rows.second().n);
		Sys.println(rows.maybe(true).x.x + " " + (rows.maybe(false).x == null));
		Sys.println(rows.given().x + rows.local().x.x);
		var texts = new Texts();
		Sys.println(texts.first().x + texts.second().x + texts.maybe(false).x + texts.given() + texts.local().x);
		var calls = new Calls();
		Sys.println(calls.first().x(1) + calls.second().x + calls.given()(2) + calls.local().x(3));
		var kept = new Kept("k");
		Sys.println(kept.first().x[0] + kept.second().x + kept.maybe(true).x.length + kept.given().length);
		Sys.println(new Pair({x: 9}, 1).first().x.x);
	}
}
