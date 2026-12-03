/**
	Contract (haxe_rust-epo4): an instance method of a shared class works through the borrowed
	`self_: &HxRefCell<T>` argument when `this` never escapes, and a run of plain `this` field reads
	takes one read guard.

	- `lengthSquared`, `inside`, `moveBy`, `bump`, `readThenBump`: no `self_.self_ref()`; field reads,
	  writes, and calls on `this` use `self_` directly.
	- `lengthSquared` and `inside`: the whole call-free read run shares one `__b` guard.
	- `readThenBump`: the read of `count` and the call that writes `count` stay separate, so the read
	  guard ends before `bump` takes the write lock.
	- `itself` (returned), `register` (stored), `describe` (passed), `adder` (captured by a closure):
	  `this` escapes, so they keep the owned `__hx_this` handle.
**/
class Point {
	public var x:Float;
	public var y:Float;
	public var count:Int = 0;
	public var label:String;

	public function new(x:Float, y:Float, label:String) {
		this.x = x;
		this.y = y;
		this.label = label;
	}

	public function lengthSquared():Float {
		return x * x + y * y;
	}

	public function inside(radius:Float):Bool {
		return x * x + y * y <= radius * radius && count >= 0;
	}

	public function bump():Int {
		count++;
		return count;
	}

	public function moveBy(dx:Float, dy:Float):Void {
		x = x + dx;
		y = y + dy;
		bump();
	}

	public function readThenBump():Int {
		return count * 10 + bump();
	}

	public function itself():Point {
		return this;
	}

	public function register(into:Array<Point>):Void {
		into.push(this);
	}

	public function describe():String {
		return Point.format(this);
	}

	public function adder():Int->Int {
		return n -> count + n;
	}

	static function format(p:Point):String {
		return p.label + ":" + p.count;
	}
}

class Main {
	static function main() {
		var p = new Point(3, 4, "p");
		trace(p.lengthSquared());
		trace(p.inside(5));
		p.moveBy(1, 1);
		trace(p.readThenBump());
		trace(p.itself() == p);
		var all:Array<Point> = [];
		p.register(all);
		trace(all[0] == p);
		trace(p.describe());
		trace(p.adder()(5));
	}
}
