class Pool<T> {
	static var created = 0;
	static function __init__() { created = 1; Sys.println("init Pool"); }
	public var item:T;
	public function new(i:T) { item = i; created++; }
	public static function made() return created;
}
abstract Meters(Float) from Float to Float {
	static var unit:String;
	static function __init__() { unit = "m"; Sys.println("init Meters"); }
	public function show() return this + unit;
}
abstract Pair<T>(Array<T>) {
	static var made = 0;
	static function __init__() { made = 10; }
	public function new(a:T, b:T) { this = [a, b]; made++; }
	public function text() return this.join("+") + made;
}
class Named {
	public static function hx_class_init() Sys.println("user method");
	static function __init__() Sys.println("init Named");
}
class Camel {
	public static function hxClassInit() Sys.println("camel method");
	public static function hxClassInit_() Sys.println("camel method 2");
	static function __init__() Sys.println("init Camel");
}
class Main {
	static function main() {
		new Pool(1);
		new Pool("a");
		Sys.println(Pool.made());
		var m:Meters = 2.5;
		Sys.println(m.show());
		Sys.println(new Pair(1, 2).text());
		Named.hx_class_init();
		Camel.hxClassInit();
		Camel.hxClassInit_();
	}
}
