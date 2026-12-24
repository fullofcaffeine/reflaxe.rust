// Reflect.getProperty and setProperty call getters and setters (haxe_rust-nzxk).
class Temp {
	public var celsius(default, set):Float = 10;
	public var fahrenheit(get, set):Float;
	public var plain:Int = 1;
	public function new() {}
	function set_celsius(v:Float):Float { Sys.println("set"); return celsius = v; }
	function get_fahrenheit():Float return celsius * 9 / 5 + 32;
	function set_fahrenheit(v:Float):Float { celsius = (v - 32) * 5 / 9; return v; }
}
class Main {
	static function main() {
		var t = new Temp();
		Sys.println(Reflect.getProperty(t, "fahrenheit"));
		Reflect.setProperty(t, "fahrenheit", 212);
		Sys.println(Reflect.getProperty(t, "celsius"));
		Reflect.setProperty(t, "plain", 7);
		Sys.println(Reflect.getProperty(t, "plain") + " " + t.plain);
		var o = {a: 1};
		Reflect.setProperty(o, "a", 2);
		Sys.println(Reflect.getProperty(o, "a"));
		Sys.println(Reflect.getProperty(o, "b"));
	}
}
