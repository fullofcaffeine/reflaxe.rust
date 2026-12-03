/**
	Instance methods that borrow their receiver (haxe_rust-epo4) must behave exactly like Haxe.

	A method whose `this` never escapes works through the borrowed cell, and a run of plain `this`
	field reads shares one read guard. These cases check that identity, aliasing, reentrant writes,
	property getters with side effects, closures, inheritance, exceptions, and Dynamic receivers are
	unchanged.
**/
class Vec {
	public var x:Float;
	public var y:Float;
	public var tick(get, never):Int;

	var ticks:Int = 0;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	function get_tick():Int {
		ticks++;
		x = x + 1;
		return ticks;
	}

	public function len2():Float {
		return x * x + y * y;
	}

	public function scaled(k:Float):Float {
		return x * k + y * k - x;
	}

	public function withGetter():Float {
		// The getter writes `x` between the two reads.
		return x + tick + x;
	}

	public function bumpX():Float {
		x = x + 10;
		return 1;
	}

	public function reentrant():Float {
		// The call writes `x` between two read runs of the same expression.
		return x * y + bumpX() + x * y;
	}

	public function reentrantNested():Float {
		return x + (bumpX() * y) + x;
	}

	public function compareThenWrite():Bool {
		return x < y || (bumpX() > 0 && x > y);
	}

	public function checked():Float {
		if (x * x + y * y > 1000)
			throw "too far";
		return x + y;
	}

	public dynamic function hook():Float {
		return x + y;
	}

	public function viaHook():Float {
		return hook() + x * y;
	}

	public function itself():Vec {
		return this;
	}

	public function same(other:Vec):Bool {
		return this == other;
	}

	public function addTo(list:Array<Vec>):Int {
		list.push(this);
		return list.length;
	}

	public function asDynamic():Dynamic { // dynamic-usage-guard: allow fixture boxes `this` into Dynamic to check identity
		return this;
	}

	public function reader():Void->Float {
		return () -> x * y + len2();
	}

	public function methodValue():Void->Float {
		return len2;
	}
}

class Shape {
	public var w:Float;
	public var h:Float;
	public var calls:Int = 0;

	public function new(w:Float, h:Float) {
		this.w = w;
		this.h = h;
	}

	public function area():Float {
		calls++;
		return w * h;
	}

	public function name():String {
		return "shape";
	}

	public function describe():String {
		return name() + ":" + area() + ":" + (w * w + h * h) + ":" + calls;
	}

	public function grow(k:Float):Void {
		w = w * k;
		h = h * k;
	}
}

class Square extends Shape {
	public function new(side:Float) {
		super(side, side);
	}

	override public function area():Float {
		return super.area() + w * h - w * h + 1;
	}

	override public function name():String {
		return "square";
	}

	public function both():Float {
		return super.area() * 2 + area();
	}
}

class Main {
	static function main() {
		var v = new Vec(3, 4);
		Sys.println("len2:" + v.len2());
		Sys.println("scaled:" + v.scaled(2));
		Sys.println("getter:" + v.withGetter() + ":" + v.x);
		Sys.println("reentrant:" + v.reentrant() + ":" + v.x);
		Sys.println("nested:" + v.reentrantNested() + ":" + v.x);
		Sys.println("compare:" + v.compareThenWrite() + ":" + v.x);
		var far = new Vec(40, 40);
		try {
			far.checked();
			Sys.println("checked:no-throw");
		} catch (e:String) {
			Sys.println("checked:" + e);
		}
		// The read guard ended during unwinding, so writing the same object works.
		far.bumpX();
		Sys.println("after-throw:" + far.x + ":" + new Vec(1, 2).checked());

		Sys.println("hook:" + v.viaHook());
		v.hook = () -> 100.0;
		Sys.println("hook-replaced:" + v.viaHook());

		Sys.println("itself:" + (v.itself() == v) + ":" + v.same(v) + ":" + v.same(far));
		var list:Array<Vec> = [];
		Sys.println("addTo:" + v.addTo(list) + ":" + (list[0] == v));
		var alias = list[0];
		alias.x = 2;
		Sys.println("alias:" + v.x + ":" + v.len2());

		var r = v.reader();
		v.y = 1;
		Sys.println("closure:" + r());
		var m = v.methodValue();
		v.x = 5;
		Sys.println("method-value:" + m());

		// `this` boxed into Dynamic keeps its identity; reflection writes reach the same object.
		var d:Dynamic = v.asDynamic(); // dynamic-usage-guard: allow fixture boxes `this` into Dynamic to check identity
		var back:Vec = cast d;
		Reflect.setField(v, "x", 6.0);
		Sys.println("dynamic:" + back.x + ":" + Std.string(Reflect.field(v, "y")) + ":" + (back == v) + ":" + back.len2() + ":" + back.scaled(3));

		var s:Shape = new Square(2);
		Sys.println("describe:" + s.describe());
		s.grow(2);
		Sys.println("grown:" + s.describe());
		var sq = new Square(3);
		Sys.println("both:" + sq.both() + ":" + sq.calls);
		var plain = new Shape(2, 5);
		Sys.println("plain:" + plain.describe());
		var shapes:Array<Shape> = [plain, sq, s];
		var total = 0.0;
		for (shape in shapes)
			total += shape.area();
		Sys.println("total:" + total);
	}
}
