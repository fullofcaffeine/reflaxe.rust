/**
	A `Null<Mid>` value written to a required interface field and to a nullable interface field, where
	`Mid` has subclasses (haxe_rust-majl with haxe_rust-yptp). The two fields are stored differently and
	each needs exactly one conversion to the interface. Converting twice does not compile.
**/
interface Named { function name():String; }
class Mid implements Named {
	public function new() {}
	public function name():String return "mid";
}
class Leaf extends Mid {
	public function new() super();
	override public function name():String return "leaf";
}
class Holder {
	public var named:Named;
	public var maybe:Null<Named>;
	public function new(n:Named) { named = n; maybe = null; }
	public function put(m:Null<Mid>) { named = m; maybe = m; }
}
class SubHolder extends Holder { public function new(n:Named) super(n); }
class Main {
	static function pick(leaf:Bool):Null<Mid> return leaf ? new Leaf() : new Mid();
	static function store(h:Holder, m:Null<Mid>) { h.named = m; h.maybe = m; }
	static function main() {
		var h = new Holder(new Mid());
		h.put(pick(true));
		Sys.println(h.named.name() + " " + h.maybe.name());
		var s:Holder = new SubHolder(new Leaf());
		store(s, pick(false));
		Sys.println(s.named.name() + " " + s.maybe.name());
		s.maybe = null;
		Sys.println(s.maybe == null);
	}
}
