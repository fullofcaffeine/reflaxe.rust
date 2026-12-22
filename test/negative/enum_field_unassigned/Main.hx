enum Shape {
	Circle(radius:Float);
	Square(side:Float);
}

/** A field that a constructor may leave unassigned: Haxe would read null, which the Rust enum lacks. **/
class Holder {
	public var known:Shape = Square(1);
	public var maybe:Null<Shape>;
	public var later:Shape;

	public function new(flag:Bool) {
		if (flag)
			later = Circle(2.5);
	}
}

class Main {
	#if unassigned_static
	/** A static field without an initial value has the same problem. **/
	static var shared:Shape;
	#end

	static function main():Void {
		#if unassigned_static
		Sys.println(Std.string(shared));
		#else
		Sys.println(Std.string(new Holder(false).later));
		#end
	}
}
