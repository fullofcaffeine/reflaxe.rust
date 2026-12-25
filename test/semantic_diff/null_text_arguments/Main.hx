class Base {
	final label:String;
	public function new(label:String = "base", size:Int = 3) { this.label = label + size; }
	public function show(prefix:String = "[", ?more:String):String { prefix += "!"; return prefix + label + more; }
}
class Child extends Base {
	public function new(l:String, n:Null<Int>) super(l, n);
	override public function show(prefix:String = "(", ?more:String):String { var none:String = null; return prefix + super.show(none, more); }
}
class Main {
	static function s(x:String = "d", ?y:String, z:Array<Int> = null):String return x + "," + y + "," + z;
	static function later(x:String = "late"):Void->String return () -> x;
	static function unused(x:String = "u"):Int return 1;
	static function main() {
		var n:String = null;
		Sys.println(s(n)); Sys.println(s(n, n)); Sys.println(s("a", "b", [1]));
		var a:Null<String> = null; Sys.println(s(a));
		Sys.println(new Base(n).show(n)); Sys.println(new Child(n, null).show(n, "m")); Sys.println(new Child("c", 4).show());
		Sys.println(later(n)() + later("x")() + unused(n));
	}
}
