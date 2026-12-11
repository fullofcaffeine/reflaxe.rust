/**
	A null reference stored in a `Dynamic` value is `null` there (haxe_rust-gs1p): a class, an interface,
	an array, an anonymous record and a function value. The boxed value compares equal to null, prints
	as `null`, is not of its class, converts back to a null reference, and survives a Dynamic array and map.
**/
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

typedef Link = {
	var parent:Null<Square>;
	var kids:Null<Array<Int>>;
	var shape:Null<Shape>;
	var next:Null<Link>;
	var run:Null<Int->Int>;
}

class Main {
	static function makeLink(parent:Null<Square>):Link {
		return {parent: parent, kids: null, shape: null, next: null, run: null};
	}

	static function describe(label:String, value:Dynamic):Void { // dynamic-usage-guard: allow test observes Dynamic null boxing
		Sys.println(label + ": " + (value == null) + " " + (value != null) + " " + Std.string(value) + " " + Std.isOfType(value, Square));
	}

	static function main():Void {
		var square:Null<Square> = null;
		var shape:Null<Shape> = null;
		var numbers:Null<Array<Int>> = null;
		var record:Null<{x:Int}> = null;
		var callback:Null<Int->Int> = null;
		describe("class", square);
		describe("interface", shape);
		describe("array", numbers);
		describe("record", record);
		describe("function", callback);

		var present:Null<Square> = new Square(3);
		describe("present", present);

		var boxed:Dynamic = square; // dynamic-usage-guard: allow test observes Dynamic null boxing
		var back:Null<Square> = boxed;
		Sys.println("back " + (back == null));
		var boxedShape:Dynamic = shape; // dynamic-usage-guard: allow test observes Dynamic null boxing
		var backShape:Null<Shape> = boxedShape;
		Sys.println("back shape " + (backShape == null));

		var items:Array<Dynamic> = [square, present, numbers]; // dynamic-usage-guard: allow test observes Dynamic null boxing
		var nulls = 0;
		for (item in items)
			if (item == null)
				nulls++;
		Sys.println("nulls " + nulls + " of " + items.length);

		var table = new haxe.ds.StringMap<Dynamic>(); // dynamic-usage-guard: allow test observes Dynamic null boxing
		table.set("square", square);
		Sys.println("map " + (table.get("square") == null) + " " + table.exists("square"));

		// Record fields store their values as Dynamic, so a null reference must read back as null.
		var link = makeLink(square);
		Sys.println("link " + (link.parent == null) + " " + (link.kids == null) + " " + (link.shape == null) + " " + (link.next == null)
			+ " " + (link.run == null));
		link.next = makeLink(new Square(2));
		link.kids = [1, 2];
		Sys.println("link set " + (link.next == null) + " " + link.next.parent.area() + " " + link.kids.length);
		link.next.parent = null;
		Sys.println("link cleared " + (link.next.parent == null));
		var links:Array<Link> = [makeLink(null), makeLink(new Square(4))];
		for (item in links)
			Sys.println("item " + (item.parent == null ? "none" : "" + item.parent.area()));

		try {
			throw square;
		} catch (e:Square) {
			Sys.println("caught as Square");
		} catch (e:Dynamic) { // dynamic-usage-guard: allow test observes catch dispatch of a null class value
			Sys.println("caught as Dynamic " + (e == null)); // dynamic-usage-guard: allow test observes catch dispatch of a null class value
		}
	}
}
