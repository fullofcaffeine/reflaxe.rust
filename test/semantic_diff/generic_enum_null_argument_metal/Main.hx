// A generic enum with an optional value, given for the type of a class that tests it for null.
enum Two<A> {
	One(a:A);
	Pair(a:A, ?b:A);
	Nil;
}

class Leaf<V> {
	public var v:V;
	public var d:V;

	public function new(v:V, ?d:V) {
		this.v = v;
		this.d = d == null ? v : d;
	}
}

class Main {
	static function kept<T>(a:T):Void {
		var leaf = new Leaf<Null<T>>(a);
		Sys.println(Std.string(leaf.v) + Std.string(leaf.d) + Std.string(new Leaf<Null<T>>(null, a).d) + Std.string(new Leaf<Null<T>>(null).d));
	}

	static function pair<T>(a:T):Void {
		var n:Null<T> = a;
		var e:Two<Null<T>> = Pair(n);
		Sys.println(Std.string(e) + Std.string((Pair(n, n) : Two<Null<T>>)));
	}

	static function main() {
		kept(One(1));
		kept(Pair("a", "b"));
		kept(3);
		pair(2);
		pair("t");
		pair(One(true));
		Sys.println(Std.string(new Leaf<Two<Int>>(Nil, One(4)).d));
	}
}
