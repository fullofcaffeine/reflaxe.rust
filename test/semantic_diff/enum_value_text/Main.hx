/**
	An enum value prints its constructor and arguments, as Haxe does, when it is concatenated into a
	string, interpolated, passed to Std.string, or held in Dynamic (haxe_rust-a5e5). The arguments cover
	numbers, strings, null strings, a class with and without toString, a nullable class, an array, a
	nested enum, and a generic enum over a string, an Int and another enum.
**/
class Point {
	var x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function toString():String {
		return "P" + x;
	}
}

class Plain {
	public function new() {}
}

enum Color {
	Red;
	Rgb(r:Int, g:Int, b:Int);
	Named(name:String, alpha:Float);
	At(p:Point);
	Maybe(p:Null<Point>);
	Many(items:Array<Int>);
	Obj(o:Plain);
	Flag(b:Bool, n:Null<Int>);
}

enum Box<T> {
	Empty;
	Full(v:T);
	Pair(a:T, more:Array<T>);
}

class Main {
	static function main():Void {
		var c = Rgb(1, 2, 3);
		Sys.println("c=" + c);
		Sys.println(Std.string(Red) + " " + Std.string(Named("x", 0.5)) + " " + Std.string(At(new Point(4))));
		Sys.println('maybe ${Maybe(null)} ${Maybe(new Point(2))}');
		Sys.println(Std.string(Many([1, 2])) + " " + Std.string(Obj(new Plain())) + " " + Std.string(Flag(true, null)) + " " + Std.string(Flag(false, 3)));
		// haxe.Exception carries the std's recursive StackItem enum, which must still build.
		try {
			throw new haxe.Exception("boom");
		} catch (error:haxe.Exception) {
			Sys.println(error.message);
		}
		var b:Box<String> = Full("s");
		var e:Box<Int> = Empty;
		var p:Box<Color> = Pair(Red, [c]);
		Sys.println(b + " " + e + " " + p);
		var d:Dynamic = Named(null, 1.0); // dynamic-usage-guard: allow tests an enum value printed through Dynamic
		Sys.println(d);
	}
}
