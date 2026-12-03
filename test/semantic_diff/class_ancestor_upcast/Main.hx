/**
	A value typed as a class that has subclasses can be used where an ancestor class is expected
	(haxe_rust-1gkw). Each such class is a Rust trait object, so `Mid` to `Root` is a trait-object
	upcast: as an argument, an array element, a local, a return value, a nullable value, a field, and
	through Dynamic. Field reads, writes, and `+=` work through both the Mid and the Root value, and
	a method that first appears on Mid is called through a Leaf value.
**/
class Root {
	public var name:String;
	public var count:Int = 0;

	public function new(name:String) {
		this.name = name;
	}

	public function describe():String {
		return "Root(" + name + ")";
	}

	public function bump(by:Int):Int {
		count += by;
		return count;
	}

	public function toString():String {
		return "Root<" + name + ">";
	}
}

class Mid extends Root {
	public var level:Int;

	public function new(name:String, level:Int) {
		super(name);
		this.level = level;
	}

	override public function describe():String {
		return "Mid(" + name + "," + level + ")";
	}

	public function midOnly():String {
		return "midOnly " + level;
	}

	override public function toString():String {
		return "Mid<" + name + ">";
	}
}

class Leaf extends Mid {
	public var weight:Int;

	public function new(weight:Int) {
		super("leaf", weight * 10);
		this.weight = weight;
	}

	override public function describe():String {
		return "Leaf(" + weight + ") " + super.describe();
	}
}

/** Gives Leaf a subclass, so a Leaf-typed value is a trait object too. **/
class Tip extends Leaf {
	public function new() {
		super(7);
	}

	override public function midOnly():String {
		return "tip " + super.midOnly();
	}
}

/** A generic hierarchy: `Wrap<Int>` to `Box<Int>` is the same upcast with type arguments. **/
class Box<T> {
	public var items:Array<T>;

	public function new(first:T) {
		this.items = [first];
	}

	public function get():T {
		return items[0];
	}

	public function label():String {
		return "box";
	}
}

class Wrap<T> extends Box<T> {
	public var extra:Int = 1;

	public function new(first:T) {
		super(first);
	}

	override public function label():String {
		return "wrap" + extra;
	}

	public function unwrap():T {
		return items[items.length - 1];
	}
}

class IntWrap extends Wrap<Int> {
	public function new(first:Int) {
		super(first);
	}

	override public function label():String {
		return "intwrap " + super.label();
	}
}

class Holder {
	public var root:Root;

	public function new(root:Root) {
		this.root = root;
	}
}

class Main {
	static function show(r:Root):String {
		return r.describe();
	}

	static function showNullable(r:Null<Root>):String {
		return r == null ? "null" : r.describe();
	}

	static function showMid(m:Mid):String {
		return m.midOnly() + " / " + m.describe();
	}

	static function asRoot(m:Mid):Root {
		return m;
	}

	static function showBox(b:Box<Int>):String {
		return b.label() + "=" + b.get();
	}

	static function main() {
		var m:Mid = new Leaf(4);
		Sys.println("argument: " + show(m));

		var arr:Array<Root> = [m, new Root("plain"), new Mid("m2", 2)];
		arr.push(m);
		for (r in arr)
			Sys.println("element: " + r.describe());

		var back:Root = m;
		Sys.println("local: " + back.describe());
		Sys.println("return: " + asRoot(m).describe());

		var nm:Null<Mid> = m;
		var nr:Null<Root> = nm;
		Sys.println("nullable: " + showNullable(nr) + " " + showNullable(nm));
		var noMid:Null<Mid> = null;
		var noRoot:Null<Root> = noMid;
		Sys.println("nullable null: " + showNullable(noRoot) + " " + showNullable(noMid));

		var holder = new Holder(m);
		Sys.println("field: " + holder.root.describe());
		holder.root = new Mid("other", 3);
		Sys.println("field set: " + holder.root.describe());

		var d:Dynamic = back; // dynamic-usage-guard: allow fixture for a class value boxed into Dynamic after an upcast
		var dm:Dynamic = m; // dynamic-usage-guard: allow fixture for a class value boxed into Dynamic after an upcast
		Sys.println("dynamic: " + Std.string(m) + " " + Std.string(back) + " " + d + " " + dm);
		Sys.println("is: " + Std.isOfType(back, Mid) + " " + Std.isOfType(back, Leaf) + " " + Std.isOfType(m, Tip) + " " + (back == m));

		m.name = "renamed";
		m.level += 5;
		m.count += 3;
		back.count += 2;
		back.name += "!";
		Sys.println("fields: " + m.name + " " + m.level + " " + m.count + " " + back.count + " " + back.name);
		Sys.println("methods: " + m.bump(10) + " " + back.bump(1) + " " + m.count);

		var leaf:Leaf = new Tip();
		Sys.println("leaf: " + leaf.midOnly() + " " + leaf.weight + " " + leaf.level + " " + leaf.name);
		var leafAsMid:Mid = leaf;
		var leafAsRoot:Root = leaf;
		Sys.println("leaf upcast: " + leafAsMid.midOnly() + " | " + leafAsRoot.describe() + " | " + show(leaf) + " | " + showMid(leaf));
		leafAsRoot.count += 4;
		Sys.println("leaf shared: " + leaf.count + " " + leafAsMid.count);

		var w:Wrap<Int> = new IntWrap(5);
		var b:Box<Int> = w;
		b.items.push(6);
		w.extra += 1;
		Sys.println("generic: " + showBox(w) + " " + b.get() + " " + w.unwrap() + " " + b.label());
	}
}
