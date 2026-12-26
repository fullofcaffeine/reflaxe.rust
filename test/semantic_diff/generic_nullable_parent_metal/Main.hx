// A generic class gives its parent or interface `Null<T>` for a type parameter (haxe_rust-x10s).
interface Conv<A> {
	var last:A;
	function conv(v:A):A;
	function mix<R>(v:A, r:R):R;
}

class AnyConv<T> implements Conv<Null<T>> {
	public var last:Null<T>;
	public var seen:Array<Null<T>> = [];

	public function new() {}

	public function conv(v:Null<T>):Null<T> {
		seen.push(v);
		last = v;
		return v;
	}

	public function mix<R>(v:Null<T>, r:R):R {
		Sys.println(v == null);
		return r;
	}
}

class Leaf<V> {
	public var v:V;

	public function new(v:V) this.v = v;

	public function get():V return v;

	public function swap(n:V):V {
		var old = v;
		v = n;
		return old;
	}
}

class Sub<H> extends Leaf<Null<H>> {
	public function new(h:Null<H>) super(h);

	public function has():Bool return v != null;

	override public function swap(n:Null<H>):Null<H> {
		var old = super.swap(n);
		return old == null ? n : old;
	}
}

class Low extends Sub<String> {
	public function both():String return get() + "/" + v;
}

class Item {
	public var n:Int;

	public function new(n:Int) this.n = n;
}

enum Color { Red; Rgb(r:Int); }

enum Two<A> { One(a:A); None2; }

class Quiet<V> {
	var v:V;

	public function new(v:V) this.v = v;

	public function get():V return v;
}

class Maybe<H> {
	var h:Null<H>;

	public function new(h:Null<H>) this.h = h;

	public function a():Bool return new Quiet<Null<Null<H>>>(h).get() != null;
	public function b():Bool return new Quiet<Map<String, Null<H>>>(["k" => h]).get().get("k") != null;
	public function c():Bool return new Quiet<H->Null<H>>(x -> x).get()(h) != null;
	public function e():Bool return new Quiet<{f:Null<H>}>({f: h}).get().f != null;
}

class Main {
	static function drive<A>(name:String, c:Conv<A>, a:A, b:A):Void {
		Sys.println(name + " " + c.conv(a) + " " + c.conv(b) + " " + c.last + " " + c.mix(a, "r") + " " + c.mix(b, 2));
	}

	static function show<A>(name:String, leaf:Leaf<A>, next:A):Void {
		Sys.println(name + " " + leaf.get() + " " + leaf.swap(next) + " " + leaf.v);
		leaf.v = next;
		Sys.println(leaf.get());
	}

	static function inside<T>(name:String, value:T, leaf:Leaf<Null<T>>):Void {
		var all:Array<Null<T>> = [leaf.get(), leaf.v, leaf.swap(value), leaf.swap(null)];
		var sub:Sub<T> = new Sub(value);
		all.push(sub.get());
		all.push(sub.swap(null));
		all.push(sub.v);
		Sys.println(name + " " + all + " " + sub.has());
	}

	static function main() {
		var ints = new AnyConv<Int>();
		drive("int", ints, null, 3);
		Sys.println(ints.seen);
		drive("text", new AnyConv<String>(), "a", null);
		drive("color", new AnyConv<Color>(), Rgb(2), null);

		var sub = new Sub<Int>(null);
		Sys.println(sub.has() + " " + sub.get() + " " + sub.v);
		show("int", sub, 4);
		Sys.println(sub.has() + " " + sub.v);
		show("text", new Sub("t"), null);
		show("bool", new Sub(true), false);
		show("color", new Sub(Red), null);
		var item = new Sub(new Item(5));
		Sys.println(item.get().n + item.v.n);
		Sys.println(item.swap(null).n);
		Sys.println(item.get() == null);
		Sys.println(new Low("low").both());
		var text:String = new Sub("own").get();
		Sys.println(text.length);
		var wrapped = new Maybe(One(1));
		Sys.println([wrapped.a(), wrapped.b(), wrapped.c(), wrapped.e()]);
		inside("int", 1, new Leaf<Null<Int>>(null));
		inside("text", "a", new Sub<String>("b"));
	}
}
