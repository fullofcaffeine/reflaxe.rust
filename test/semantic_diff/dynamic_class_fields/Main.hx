/**
	Reads and writes fields of class instances held as `Dynamic` (haxe_rust-6tyc).

	`d.field` on a `Dynamic` that holds a class instance must read the instance field, and
	`d.field = v` must store into it, as on the Haxe interpreter. Like the interpreter, this reads
	and writes the stored value: a property getter or setter is not called, a property without
	storage, a static, a method, or an unknown name reads null.
**/
enum Color {
	Red;
	Green;
}

class Plain {
	public var i:Int;
	public var f:Float;
	public var b:Bool;
	public var s:String;
	public var ns:Null<String>;
	public var ni:Null<Int>;
	public var c:Color;
	public var arr:Array<Int>;
	public var child:Null<Plain>;
	var secret:Int;
	public var ro(default, null):Int;
	@:isVar public var iv(get, set):Int;
	public var pure(get, never):Int;
	public static var st:Int = 5;

	public function new(i:Int) {
		this.i = i;
		f = 2.5;
		b = true;
		s = "héllo";
		ns = null;
		ni = null;
		c = Green;
		arr = [1, 2, 3];
		child = null;
		secret = 7;
		ro = 11;
		iv = 3;
	}

	function get_iv():Int {
		return iv * 10;
	}

	function set_iv(v:Int):Int {
		return iv = v + 1;
	}

	function get_pure():Int {
		return 42;
	}

	public function method():Int {
		return 1;
	}
}

class Base {
	public var x:Int;

	public function new() {
		x = 1;
	}
}

class Sub extends Base {
	public var y:String;

	public function new() {
		super();
		y = "sub";
	}
}

interface Shape {
	function area():Int;
}

class Square implements Shape {
	public var side:Int;

	public function new(side:Int) {
		this.side = side;
	}

	public function area():Int {
		return side * side;
	}
}

class Gen<T> {
	public var v:T;
	public var count:Int;

	public function new(v:T) {
		this.v = v;
		count = 2;
	}
}

/** Immutable, so value-struct inference would make it a struct unless a Dynamic field table boxes it. **/
class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public function toString():String {
		return "(" + x + ", " + y + ")";
	}
}

typedef Vec2Alias = Vec2;

/** Reached only through a typedef, so the exclusion must follow it. **/
class Point3 {
	public final z:Int;

	public function new(z:Int) {
		this.z = z;
	}

	public function toString():String {
		return "z" + z;
	}
}

typedef Point3Alias = Point3;

class Holder {
	public var pos:Vec2Alias;
	public var depth:Null<Point3Alias>;
	public var items:Null<Array<Int>>;
	public var cb:Null<Void->Void>;

	public function new() {
		pos = new Vec2(1.5, 2);
		depth = new Point3(3);
		items = null;
		cb = null;
	}
}

class Main {
	static function main() {
		reads();
		nulls();
		writes();
		inheritance();
		reflect();
		others();
	}

	static function reads() {
		var p = new Plain(4);
		var d:Dynamic = p;
		Sys.println("i=" + d.i + " f=" + d.f + " b=" + d.b + " s=" + d.s + " ns=" + d.ns + " ni=" + d.ni);
		Sys.println("sum=" + (d.i + 1));
		var c:Color = d.c;
		Sys.println("green=" + (c == Green));
		var arr:Array<Int> = d.arr;
		Sys.println("arr=" + arr.length + "," + arr[1]);
		Sys.println("child=" + d.child);
		Sys.println("secret=" + d.secret + " ro=" + d.ro);
		Sys.println("iv slot=" + d.iv + " getter=" + p.iv);
		Sys.println("pure=" + d.pure + " static=" + d.st + " unknown=" + d.nothing);
		var maybe:Null<Plain> = p;
		var dm:Dynamic = maybe;
		Sys.println("nullable=" + dm.i);
		var dn:Dynamic = null;
		Sys.println("null receiver=" + dn.i);
	}

	static function nulls() {
		var p = new Plain(1);
		var d:Dynamic = p;
		Sys.println("null child=" + (d.child == null) + " not null=" + (d.child != null));
		var back:Null<Plain> = d.child;
		Sys.println("typed back=" + (back == null));
		var h = new Holder();
		var dh:Dynamic = h;
		Sys.println("null items=" + (dh.items == null) + " cb=" + (dh.cb == null) + " items=" + dh.items);
		var items:Null<Array<Int>> = dh.items;
		Sys.println("typed items=" + (items == null));
		Sys.println("pos=" + dh.pos + " x=" + dh.pos.x + " y=" + dh.pos.y + " depth=" + dh.depth + " z=" + dh.depth.z);
		h.items = [4];
		Sys.println("items now=" + (dh.items != null));
	}

	static function writes() {
		var p = new Plain(1);
		var d:Dynamic = p;
		d.i = 5;
		d.f = 0.25;
		d.b = false;
		d.s = "w";
		d.ni = 3;
		d.ns = "set";
		d.iv = 8;
		Sys.println("typed i=" + p.i + " f=" + p.f + " b=" + p.b + " s=" + p.s + " ni=" + p.ni + " ns=" + p.ns + " iv=" + p.iv);
		Sys.println("dynamic i=" + d.i + " ni=" + d.ni + " ns=" + d.ns);
		d.ni = null;
		d.ns = null;
		d.s = null;
		Sys.println("cleared ni=" + p.ni + " ns=" + p.ns + " s=" + p.s);
		var other = new Plain(9);
		d.child = other;
		Sys.println("child i=" + d.child.i + " same=" + (p.child == other));
		other.i = 10;
		Sys.println("shared child i=" + d.child.i);
		d.child = null;
		Sys.println("child cleared=" + (p.child == null));
		var alias:Dynamic = d;
		alias.i = 12;
		Sys.println("alias i=" + p.i + " " + d.i);
	}

	static function inheritance() {
		var sub = new Sub();
		var base:Base = sub;
		var db:Dynamic = base;
		Sys.println("base-typed x=" + db.x + " y=" + db.y);
		db.y = "changed";
		db.x = 2;
		Sys.println("written x=" + sub.x + " y=" + sub.y);
		var ds:Dynamic = new Sub();
		Sys.println("concrete x=" + ds.x + " y=" + ds.y);
		var shape:Shape = new Square(3);
		var dsh:Dynamic = shape;
		Sys.println("interface side=" + dsh.side + " area=" + shape.area());
		dsh.side = 4;
		Sys.println("interface area=" + shape.area());
		var items:Array<Dynamic> = [new Base(), new Sub(), new Square(2)];
		for (item in items)
			Sys.println("item x=" + item.x + " side=" + item.side);
		var g = new Gen<Int>(4);
		var dg:Dynamic = g;
		Sys.println("generic count=" + dg.count);
	}

	static function reflect() {
		var p = new Plain(6);
		var d:Dynamic = p;
		Sys.println("reflect i=" + Reflect.field(d, "i") + " has=" + Reflect.hasField(d, "i") + " missing=" + Reflect.hasField(d, "nothing"));
		Reflect.setField(d, "i", 13);
		Sys.println("reflect set i=" + p.i);
	}

	static function others() {
		var a:Dynamic = {i: 1, s: "anon"};
		Sys.println("anon i=" + a.i + " s=" + a.s);
		a.i = 2;
		Sys.println("anon written i=" + a.i);
		var j:Dynamic = haxe.Json.parse('{"i":3,"s":"json"}');
		Sys.println("json i=" + j.i + " s=" + j.s);
	}
}
