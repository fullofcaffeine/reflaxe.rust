class Box {
	public var value:Int;
	public var handler:Int->Int;
	public function new(value:Int) { this.value = value; handler = x -> x - 1; }
	public dynamic function scale(n:Int):Int return n * value;
	public dynamic function none():Void Sys.println("none " + value);
	public dynamic function opt(a:Int, c:Int = 5, ?d:Float):String return a + c + " " + d;
	public dynamic function part(a:Int, ?b:String):String return a + (b == null ? "-" : b);
}
class Main {
	static function main() {
		var box:Dynamic = new Box(3); // dynamic-usage-guard: allow the program checks untyped values
		Sys.println(box.scale(5));
		Sys.println(box.handler(5));
		box.none();
		Sys.println(box.part(1) + box.part(2, "x"));
		Sys.println(box.opt(1) + "|" + box.opt(1, 2) + "|" + box.opt(1, 2, 0.5));
		var f:Dynamic = box.scale; // dynamic-usage-guard: allow the program checks untyped values
		Sys.println(f(2));
		box.scale = (n:Int) -> n + 100;
		Sys.println(box.scale(5));
		var typed:Box = box;
		Sys.println(typed.scale(6));
		typed.scale = n -> n - 100;
		Sys.println(box.scale(5));
		Sys.println(Reflect.isFunction(box.scale) + " " + Reflect.callMethod(box, Reflect.field(box, "scale"), [1]));
	}
}
