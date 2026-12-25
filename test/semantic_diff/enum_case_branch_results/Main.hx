import haxe.ds.Option;

enum Shape<T> {
	Point(at:T);
	Line(from:T, to:T);
	Nothing;
}

class Holder {
	public var value:Option<Dynamic> = None; // dynamic-usage-guard: allow the test is about untyped enum values

	public function new() {}
}

class Main {
	static var steps:Array<String> = [];

	static function step(name:String, value:Int):Int {
		steps.push(name);
		return value;
	}

	static function render(o:Option<Dynamic>):String // dynamic-usage-guard: allow the test is about untyped enum values
		return switch o {
			case Some(v): "some " + v;
			case None: "none";
		};

	static function shape(s:Shape<Dynamic>):String // dynamic-usage-guard: allow the test is about untyped enum values
		return switch s {
			case Point(at): "point " + at;
			case Line(from, to): "line " + from + " " + to;
			case Nothing: "nothing";
		};

	static function give(c:Bool):Option<Dynamic> // dynamic-usage-guard: allow the test is about untyped enum values
		return c ? Some(1.5) : None;

	static function pick(n:Int):Option<Dynamic> // dynamic-usage-guard: allow the test is about untyped enum values
		return switch n {
			case 0: Some(1);
			case 1: Some("text");
			case 2:
				var twice = n * 2;
				Some(twice);
			case _: None;
		};

	static function early(n:Int):Option<Dynamic> { // dynamic-usage-guard: allow the test is about untyped enum values
		if (n > 2)
			return Some(n);
		else if (n == 2)
			return Some("two");
		return None;
	}

	static function main() {
		Sys.println(render(give(true)) + ", " + render(give(false)));
		Sys.println([for (n in 0...4) render(pick(n))].join(", "));
		Sys.println([for (n in 1...4) render(early(n))].join(", "));
		var c = 1;
		var b:Option<Dynamic> = { // dynamic-usage-guard: allow the test is about untyped enum values
			c++;
			Some(c);
		};
		Sys.println(render(b) + " " + c);
		Sys.println(render(if (c > 1) Some(2) else None));
		Sys.println(shape(c > 1 ? (c > 5 ? Point("far") : Line(step("a", 1), step("b", 2))) : Nothing) + " " + steps.join(""));
		var tried:Option<Dynamic> = try Some(Std.parseInt("7") + 1) catch (e:haxe.Exception) None; // dynamic-usage-guard: allow the test is about untyped enum values
		Sys.println(render(tried));
		var holder = new Holder();
		holder.value = c > 1 ? Some("kept") : None;
		Sys.println(render(holder.value));
		b = switch c {
			case 2: Some(true);
			case _: None;
		};
		Sys.println(render(b));
		var list:Array<Option<Dynamic>> = [Some(1), c > 1 ? Some("x") : None]; // dynamic-usage-guard: allow the test is about untyped enum values
		Sys.println([for (o in list) render(o)].join(", "));
	}
}
