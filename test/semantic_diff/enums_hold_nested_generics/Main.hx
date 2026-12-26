class Holder<T> {
	public var v:T;
	public var also:Null<T> = null;
	public function new(v:T) this.v = v;
}
class World {
	public var one:Null<Holder<Holder<Int>>> = null;
	public var deep:Null<Holder<Holder<Holder<World>>>> = null;
	public function new() {}
}
enum Ev {
	Tick;
	In(w:World);
	Kept(h:Holder<Holder<String>>);
}
class Main {
	static function show(e:Ev):String return switch (e) {
		case Tick: "tick";
		case In(w): "in " + (w.one == null ? "empty" : "" + w.one.v.v) + " " + (w.deep != null);
		case Kept(h): "kept " + h.v.v;
	}
	static function main() {
		var w = new World();
		Sys.println(show(In(w)));
		w.one = new Holder(new Holder(7));
		w.deep = new Holder(new Holder(new Holder(w)));
		Sys.println(show(In(w)));
		Sys.println(show(Kept(new Holder(new Holder("a")))) + " " + show(Tick));
	}
}
