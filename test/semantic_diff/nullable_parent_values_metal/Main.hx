// Methods used as values, and optional arguments, on objects whose parent holds `Null<H>`.
interface Swapper<A> {
	function swap(n:A):A;
	function opt(?n:A):A;
}

class Leaf<V> implements Swapper<V> {
	public var v:V;

	public function new(v:V) this.v = v;

	public function opt(?n:V):V return n == null ? v : n;

	public function swap(n:V):V {
		var old = v;
		v = n;
		return old;
	}
}

class Mid<M> extends Leaf<M> {}

class Sub<H> extends Leaf<Null<H>> {
	public function new(h:Null<H>) super(h);

	override public function opt(?n:Null<H>):Null<H> return super.opt(n);

	override public function swap(n:Null<H>):Null<H> return super.swap(n);
}

class Low extends Sub<String> {
	public function new() super("low");
}

class Item {
	public var n:Int;

	public function new(n:Int) this.n = n;

	public function toString():String return "#" + n;
}

class Pair<T> {
	public var held:T;

	public function new(held:T) this.held = held;
}

class Main {
	static function pair<T>(p:Pair<Null<T>>, a:T):Void {
		var all = [p.held];
		p.held = a;
		all.push(p.held);
		p.held = null;
		all.push(p.held);
		Sys.println(all);
	}

	static function sub<T>(b:Sub<T>, a:T):Void {
		var swap = b.swap;
		var opt = b.opt;
		var all:Array<Null<T>> = [b.opt(), b.opt(a), b.opt(null), swap(a), swap(null), opt(a), opt(null), opt()];
		Sys.println(all);
	}

	static function mid<T>(m:Mid<Null<T>>, a:T):Void {
		var swap = m.swap;
		var opt = m.opt;
		var all:Array<Null<T>> = [m.swap(a), m.opt(a), m.opt(), swap(null), swap(a), opt(a), opt(), m.v];
		m.v = null;
		all.push(m.v);
		m.v = a;
		all.push(m.v);
		Sys.println(m.v == null);
		Sys.println(all);
	}

	static function any<T>(s:Swapper<Null<T>>, a:T):Void {
		var swap = s.swap;
		var opt = s.opt;
		var all:Array<Null<T>> = [s.swap(a), s.opt(a), s.opt(), s.opt(null), swap(null), swap(a), opt(a), opt()];
		Sys.println(all);
	}

	static function main() {
		sub(new Sub<Int>(null), 7);
		sub(new Low(), "t");
		sub(new Sub<Item>(new Item(1)), new Item(2));
		mid(new Mid<Null<Int>>(null), 7);
		mid(new Mid<Null<String>>("m"), "t");
		any(new Leaf<Null<Int>>(3), 7);
		any(new Sub<Item>(null), new Item(5));
		any(new Low(), "x");
		pair(new Pair<Null<Int>>(null), 7);
		pair(new Pair<Null<String>>("p"), "q");
		var numbers = new Sub<Int>(1);
		var swap = numbers.swap;
		Sys.println([numbers.opt(), numbers.opt(2), swap(3), swap(null), numbers.v]);
		var texts = new Sub<String>("a");
		var swapText = texts.swap;
		Sys.println([texts.opt(), texts.opt("b"), swapText("c"), swapText(null), texts.v]);
	}
}
