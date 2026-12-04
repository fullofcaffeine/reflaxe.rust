import rust.HashMap;
import rust.Vec;

/**
	A native `&mut self` method (`@:rustMutating`) called on a class field, `this` field, nested
	field, polymorphic field, or static field must change the field, not a copy (haxe_rust-gwoe).
**/
class Bag {
	public var items:Vec<Int>;
	public var names:HashMap<String, Int>;
	public var inner:Null<Bag>;

	public function new() {
		items = new Vec<Int>();
		names = new HashMap<String, Int>();
	}

	public function add(x:Int):Void {
		items.push(x);
		this.items.push(x * 10);
	}

	public function count():Int {
		var n = 0;
		for (_ in items)
			n++;
		return n;
	}
}

class Base {
	public var log:Vec<Int>;

	public function new() {
		log = new Vec<Int>();
	}

	public function note(x:Int):Void {
		log.push(x);
	}

	public function size():Int {
		var n = 0;
		for (_ in log)
			n++;
		return n;
	}
}

class Derived extends Base {
	public function new() {
		super();
	}

	override public function note(x:Int):Void {
		log.push(x + 100);
		super.note(x);
	}
}

class Holder {
	public static var shared:Vec<Int> = new Vec<Int>();
}

@:forward(push)
abstract Log(Vec<Int>) {
	public inline function new()
		this = new Vec<Int>();

	public inline function raw():Vec<Int>
		return this;
}

class Lazy {
	var ready = false;

	@:isVar public var values(get, null):Vec<Int>;

	public function new() {
		values = new Vec<Int>();
	}

	function get_values():Vec<Int> {
		if (!ready) {
			ready = true;
			// Inside its own accessor this is the physical field, so it changes in place.
			values.push(1);
		}
		return values;
	}
}

class Journal {
	public var entries:Log;

	public function new() {
		entries = new Log();
	}
}

class Main {
	static function vecLen(v:Vec<Int>):Int {
		var n = 0;
		for (_ in v)
			n++;
		return n;
	}

	static function main() {
		var b = new Bag();
		b.add(1);
		b.items.push(7);
		var previous = b.names.insert("a", 1);
		Sys.println("bag " + b.count() + " " + (switch (previous) {
			case Some(_): "replaced";
			case None: "new";
		}));
		var popped = b.items.pop();
		Sys.println("pop " + b.count() + " " + switch (popped) {
			case Some(v): Std.string(v);
			case None: "none";
		});
		// The argument reads the same field before the write guard is taken.
		b.items.push(vecLen(b.items));
		Sys.println("self-argument " + b.count());
		b.inner = new Bag();
		b.inner.items.push(5);
		Sys.println("nested " + b.inner.count());
		Holder.shared.push(3);
		Holder.shared.push(vecLen(Holder.shared));
		Sys.println("static " + vecLen(Holder.shared));
		var d:Base = new Derived();
		d.note(1);
		d.log.push(9);
		Sys.println("polymorphic " + d.size());
		// A fresh instance of a class with subclasses is a concrete object, not a trait object.
		new Base().log.push(1);
		var lazy = new Lazy();
		Sys.println("isVar " + vecLen(lazy.values) + " " + vecLen(lazy.values));
		// Haxe evaluates the receiver before the argument that reassigns it.
		var p = new Bag();
		var q = new Bag();
		p.items.push({
			p = q;
			5;
		});
		Sys.println("receiver-first " + q.count());
		var r = new Bag();
		var flip = q.count() == 0;
		r.items.push(flip ? {
			r = q;
			6;
		} : 7);
		Sys.println("receiver-kept " + r.count());
		var j = new Journal();
		j.entries.push(2);
		Sys.println("forward " + vecLen(j.entries.raw()));
	}
}
