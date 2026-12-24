// The class with `main` can also have instances, implement an interface and have a subclass (haxe_rust-p906.4).
interface Named { function name():String; }
class Main implements Named {
	static var count = 0;
	var x = 1;
	var items:Array<String> = [];
	public function new(start:Int = 5) { x += start; count++; }
	public function name():String return "main" + x;
	function add(s:String):Main { items.push(s); return this; }
	static function show(n:Named) Sys.println(n.name());
	static function main() {
		var app = new Main();
		show(app);
		Sys.println(app.add("a").add("b").items.length);
		show(new Other(3));
		Sys.println(count);
		Sys.println(app);
	}
}
class Other extends Main {
	public function new(n:Int) super(n);
	override public function name():String return "other/" + super.name();
}
