// Arrays print as Haxe text whatever they hold: inner arrays, nullable numbers, objects, enums, records (haxe_rust-p906.2).
enum Color { Red; Rgb(r:Int, list:Array<Array<Int>>); Rec(p:{x:Int}); }
class Item { public var n:Int; public function new(n) this.n = n; public function toString() return "Item" + n; }
class Main {
	// dynamic-usage-guard: allow the test prints through an untyped value
	static function show(d:Dynamic) Sys.println(d);
	static function main() {
		var a = [[1, 2], [3]];
		show(a);
		Sys.println(Std.string(a) + a);
		var n:Array<Null<Int>> = [1, null];
		show(n);
		show([n]);
		show([new Item(1), new Item(2)]);
		show([[new Item(3)]]);
		show([Red, Rgb(1, [[4], []]), Rec({x: 5})]);
		show([{list: [["a"], ["b", "c"]]}]);
		Sys.println(a.join("|"));
		Sys.println([["s"], null].toString());
		var none:Array<Array<Int>> = null;
		show(none);
	}
}
