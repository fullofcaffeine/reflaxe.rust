interface Named {
	function name():String;
}

class Root implements Named {
	public var next:Root;

	public function new() {}

	public function name():String
		return "root";

	public function copy(give:Bool):Root
		return give ? new Root() : null;

	public function label():String
		return next == null ? name() : name() + ">" + next.label();
}

class Mid extends Root {
	override public function name():String
		return "mid";

	override public function copy(give:Bool):Mid
		return give ? new Mid() : null;
}

class Leaf extends Mid {
	override public function name():String
		return "leaf";

	override public function label():String
		return "[" + super.label() + "]";
}

class Holder<T> {
	public var item:T;

	public function new(item:T)
		this.item = item;

	public function get():T
		return item;
}

/** Null of a class with subclasses or an interface where it crosses into other code (haxe_rust-odta). **/
class Main {
	static function nameOf(value:Named):String
		return value == null ? "none" : value.name();

	static function same<T>(value:T):T
		return value;

	static function optional(?root:Root, ?named:Named):String
		return nameOf(root) + "," + nameOf(named);

	static function caught(run:Void->String):String
		return try run() catch (e:haxe.Exception) "caught";

	static function main():Void {
		var none:Mid = null;
		var some:Mid = new Leaf();

		// Overrides that return a child class.
		var asRoot:Root = some;
		Sys.println(asRoot.copy(false) == null);
		Sys.println(nameOf(asRoot.copy(true)));

		// Links, super calls and optional arguments.
		some.next = new Mid();
		Sys.println(some.label());
		some.next = none;
		Sys.println(some.label());
		Sys.println(optional() + " " + optional(none, some) + " " + optional(some));

		// Dynamic and type tests.
		var open:Dynamic = none; // dynamic-usage-guard: allow Null crossing into untyped code is tested here.
		Sys.println(open == null);
		var back:Root = open;
		Sys.println(back == null);
		open = some;
		back = open;
		Sys.println(back == some);
		Sys.println(Std.isOfType(none, Mid));
		Sys.println(Std.isOfType(some, Leaf));
		Sys.println("text " + none);

		// Containers, generic code and closures.
		var list:Array<Root> = [some];
		list[2] = none;
		Sys.println(list.length + " " + (list[1] == null) + " " + (list[2] == null));
		list.push(null);
		Sys.println([for (item in list) nameOf(item)].join(","));
		Sys.println(list.indexOf(some) + " " + list.indexOf(null) + " " + list.contains(some));
		var map:Map<String, Named> = ["a" => some, "b" => null];
		Sys.println(nameOf(map.get("a")) + " " + (map.get("b") == null) + " " + (map.get("c") == null) + " " + map.exists("b"));
		var holder = new Holder<Root>(null);
		Sys.println(holder.get() == null);
		holder.item = some;
		Sys.println(holder.get().name());
		holder.item = null;
		Sys.println(holder.item == null);
		Sys.println(same(none) == null);
		var record:{root:Root, named:Named} = {root: null, named: some};
		Sys.println(record.root == null && record.named == some);
		record.named = record.root;
		Sys.println(record.named == null);
		var make:Bool->Root = give -> give ? some : null;
		Sys.println(make(false) == null && make(true) == some);

		// Casts keep null. Use of null throws.
		Sys.println(cast(none, Root) == null);
		var leaf:Leaf = cast none;
		Sys.println(leaf == null);
		Sys.println(caught(() -> none.name()));
		Sys.println(caught(() -> asRoot.copy(false).name()));
		Sys.println(some != null && none != some);
	}
}
