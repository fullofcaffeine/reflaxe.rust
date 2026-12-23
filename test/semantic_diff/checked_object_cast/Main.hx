interface Named {
	function label():String;
}

interface Shown extends Named {
	function show():String;
}

class Root {
	public var id:Int;

	public function new(id:Int)
		this.id = id;

	public function one():String
		return "root" + id;
}

class Mid extends Root implements Shown {
	override public function one():String
		return "mid" + id;

	public function own():String
		return "own" + id;

	public function label():String
		return "label" + id;

	public function show():String
		return "show" + id;
}

class Leaf extends Mid {
	public function leaf():String
		return "leaf" + id;
}

class Alone {
	public function new() {}
}

class Cell<T> {
	public var value:T;

	public function new(value:T)
		this.value = value;
}

class TextCell extends Cell<String> {
	public function size():Int
		return value.length;
}

class Holder {
	public var maybe:Null<Root> = null;
	public var root:Root;

	public static var shared:Null<Root> = null;

	public function new()
		root = new Root(0);
}

/** `cast(value, Type)` checks the object's own class and throws when it does not fit (haxe_rust-h906). **/
class Main {
	static var made = 0;

	static function make():Root {
		made++;
		return new Leaf(made);
	}

	static function leafOrNull(id:Int):Null<Leaf> {
		made++;
		return id == 0 ? null : new Leaf(id);
	}

	static function show(root:Null<Root>):String
		return root == null ? "null" : root.one();

	static function attempt(run:Void->String):String {
		return try run() catch (e:haxe.Exception) "refused";
	}

	static function callOne(mid:Mid):String
		return mid.one();

	static function main():Void {
		var plain:Root = new Root(1);
		var mid:Root = new Mid(2);
		var leaf:Root = new Leaf(3);

		Sys.println(cast(mid, Mid).own() + cast(leaf, Mid).own() + cast(leaf, Leaf).leaf());
		Sys.println(attempt(() -> cast(plain, Mid).one()));
		Sys.println(attempt(() -> callOne(cast(plain, Mid))));
		Sys.println(attempt(() -> cast(mid, Leaf).one()));
		Sys.println(attempt(() -> cast(leaf, Leaf).one()));
		Sys.println(cast(mid, Mid).id + cast(leaf, Leaf).id);

		var named:Named = cast(mid, Named);
		Sys.println(named.label());
		var exact:Mid = new Mid(4);
		var asNamed = cast(exact, Named);
		Sys.println(asNamed.label());
		var shown = cast(named, Shown);
		Sys.println(shown.show());
		var up = cast(shown, Named);
		Sys.println(up.label());
		Sys.println(cast(named, Mid).own());
		Sys.println(attempt(() -> cast(named, Leaf).leaf()));
		Sys.println((cast(shown, Root)).one());
		Sys.println(attempt(() -> cast(plain, Named).label()));

		Sys.println(cast(mid, Mid) == mid);
		var kept = cast(leaf, Mid);
		kept.id = 30;
		Sys.println(leaf.id);
		cast(leaf, Mid).id = 31;
		Sys.println(leaf.id);
		cast(leaf, Mid).id += 2;
		Sys.println(leaf.id);

		Sys.println(cast(make(), Leaf).leaf() + made);
		var maybe:Null<Root> = leaf;
		var maybeMid:Null<Mid> = cast(maybe, Mid);
		Sys.println(maybeMid.own());

		var noLeaf:Null<Leaf> = null;
		var noRoot:Null<Root> = cast(noLeaf, Root);
		Sys.println(noRoot == null);
		var noNamed:Null<Named> = cast(noLeaf, Named);
		Sys.println(noNamed == null);
		var noMid:Null<Mid> = null;
		noRoot = cast(noMid, Root);
		Sys.println(noRoot == null);
		noLeaf = new Leaf(40);
		noRoot = cast(noLeaf, Root);
		Sys.println(noRoot.one());
		var exactLeaf = new Leaf(41);
		Sys.println(cast(exactLeaf, Named).label() + cast(exactLeaf, Root).one() + cast(exactLeaf, Mid).id);
		Sys.println(cast(noLeaf, Named).label() + cast(maybeMid, Named).label() + cast(maybeMid, Root).one());
		Sys.println(callOne(cast(exactLeaf, Mid)) + [cast(exactLeaf, Root)][0].one());
		var typedByCast = cast(exactLeaf, Root);
		Sys.println(typedByCast.one());

		made = 0;
		var holder = new Holder();
		holder.maybe = cast(leafOrNull(50), Root);
		Holder.shared = cast(leafOrNull(51), Root);
		holder.root = cast(leafOrNull(52), Root);
		var list:Array<Null<Root>> = [null];
		list[0] = cast(leafOrNull(53), Root);
		var record:{?r:Root} = {};
		record.r = cast(leafOrNull(54), Root);
		Sys.println(show(holder.maybe) + show(Holder.shared) + show(holder.root) + show(list[0]) + show(record.r) + made);
		holder.maybe = cast(leafOrNull(0), Root);
		Holder.shared = cast(leafOrNull(0), Root);
		list[0] = cast(leafOrNull(0), Root);
		record.r = cast(leafOrNull(0), Root);
		Sys.println(show(holder.maybe) + show(Holder.shared) + show(list[0]) + show(record.r) + made);
		var lastUse:Null<Leaf> = new Leaf(55);
		holder.maybe = cast(lastUse, Root);
		Sys.println(show(holder.maybe));
		cast(exactLeaf, Root).id = 56;
		cast(exactLeaf, Root).id++;
		cast(exactLeaf, Root).id += 2;
		Sys.println(exactLeaf.id + cast(exactLeaf, Root).id);
		noLeaf = null;
		noRoot = cast(cast(noLeaf, Mid), Root);
		Sys.println(show(noRoot));
		Sys.println(show(cast(noLeaf, Root)) + show(cast(exactLeaf, Root)));
		noRoot = made > 0 ? cast(noLeaf, Root) : cast(exactLeaf, Root);
		Sys.println(show(noRoot));
		var asText:Dynamic = cast(exactLeaf, Root); // dynamic-usage-guard: allow An upcast value boxed as Dynamic is tested here.
		Sys.println(Std.string(asText == exactLeaf));

		var badge:{owner:Named} = {owner: exact};
		Sys.println(badge.owner.label() + exact.label());

		var cell:Cell<String> = new TextCell("four");
		Sys.println(cast(cell, TextCell).size());
		Sys.println(attempt(() -> "" + cast(new Cell("x"), TextCell).size()));

		var roots:Array<Root> = [mid, leaf];
		for (root in roots)
			Sys.println(cast(root, Mid).own());
		var trusted:Mid = cast leaf;
		Sys.println(trusted.own());
	}
}
