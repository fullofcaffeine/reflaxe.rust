// An inherited method that makes an object of its own class with other type arguments.
class Pair<A, B> {
	public var a:Null<A>;
	public var b:Null<B>;

	public function new(a:Null<A>, b:Null<B>) {
		this.a = a;
		this.b = b;
	}

	public function flip():Pair<B, A> return new Pair(b, a);

	public function twice():Pair<B, B> return new Pair(b, b);

	public function none():Pair<B, A> return new Pair(null, null);
}

class Two<A, B> {
	public var a:A;
	public var b:B;

	public function new(a:A, b:B) {
		this.a = a;
		this.b = b;
	}

	public function flip():Two<B, A> return new Two(b, a);
}

class D<K> extends Pair<Array<K>, K> {
	public function new(k:Null<K>) super(k == null ? null : [k], k);
}

class Named extends Pair<Int, String> {}
class E<K> extends Two<K, Array<K>> {}
class F extends Two<Int, String> {}

class Main {
	static function show<A, B>(p:Pair<A, B>):Void
		Sys.println(Std.string(p.a) + " " + Std.string(p.b));

	static function main() {
		var d = new D<Int>(5);
		show(d.flip());
		show(d.flip().flip());
		show(d.twice());
		show(d.none());
		show(new D<String>(null).flip());
		show(new Named(1, "x").flip());
		show(new Named(null, null).flip());
		show(new Pair(2.5, true).flip());
		var e = new E("k", ["l"]);
		Sys.println(e.flip().a.length + e.flip().b);
		var f = new F(3, "f");
		Sys.println(f.flip().a + f.flip().b);
	}
}
