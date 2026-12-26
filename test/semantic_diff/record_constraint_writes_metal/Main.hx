class Item { public var value:String; public var opt:Null<Int> = null; public var n:Int = 1; public function new(v:String) value = v; }
class Tools {
	public static function mark<T:{var value:String;}>(item:T, s:String):String { item.value = s + item.value; return item.value; }
	public static function add<T:{var value:String;}>(item:T, s:String):Void item.value += s;
	public static function opt<T:{var opt:Null<Int>;}>(item:T, v:Null<Int>):Bool { item.opt = v; return item.opt == null; }
	public static function five<T:{var opt:Null<Int>;}>(item:T):Void item.opt = 5;
	public static function up<T:{var n:Int;}>(item:T):Int { item.n = item.n + 2; item.n++; item.n *= 3; return item.n; }
}
class Main {
	static function main() {
		var item = new Item("a");
		Sys.println(Tools.mark(item, "x") + " " + item.value);
		Tools.add(item, "!");
		Sys.println(item.value);
		Sys.println(Tools.opt(item, 3) + " " + Tools.opt(item, null));
		Tools.five(item);
		Sys.println(item.opt);
		Sys.println(Tools.up(item) + " " + item.n);
		var record = {value: "r"};
		Sys.println(Tools.mark(record, "y") + " " + record.value);
	}
}
