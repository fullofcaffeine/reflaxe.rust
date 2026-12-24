// A field or static variable without a value is null, also for arrays and functions (haxe_rust-8gha).
class Table {
	var values:Array<Int>;
	var names:Array<String>;
	public var changed:Int->Int;
	public dynamic function rule(i:Int):Int return i + 1;
	public function new() {}
	public function get(i:Int):Int { if (values == null) fill(); return values[i]; }
	function fill() { values = [for (i in 0...4) i * 2]; if (changed != null) changed(0); }
	public function state():String return (values == null) + " " + (names == null) + " " + (changed == null);
}
class Child extends Table {
	public var more:Array<Table>;
	public function new() { super(); }
}
class Main {
	static var shared:Array<Int>;
	static var hook:Void->Void;
	static function main() {
		var table = new Table();
		Sys.println(table.state() + " " + table.get(2) + " " + table.state() + " " + table.rule(1));
		var child = new Child();
		var seen = 0;
		child.changed = i -> { seen++; return i; };
		Sys.println(child.state() + " " + (child.more == null) + " " + child.get(3) + " " + seen);
		Sys.println((shared == null) + " " + (hook == null));
		shared = [1]; hook = () -> Sys.println("hook " + shared.length); hook();
		Sys.println(Std.isOfType(new Child().more, Array));
		Sys.println(haxe.crypto.Base64.decode("aGk=").toString() + haxe.crypto.Base64.encode(haxe.io.Bytes.ofString("hi")));
	}
}
