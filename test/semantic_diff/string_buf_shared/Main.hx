// A StringBuf that is passed around, stored, captured and boxed (haxe_rust-sw6j).
class Item { var log:StringBuf; public function new(l) log = l; public function toString() { log.add("[seen]"); return "item"; } }
class Main {
	static function fill(b:StringBuf, n:Int) for (i in 0...n) { b.add(i); b.addChar(" ".code); }
	static function main() {
		var b = new StringBuf(); fill(b, 5); b.addSub("abcdef", 2, 3); b.addSub("xyz", 1); b.add(null); b.add(1.5); b.add([1, 2]);
		Sys.println(b.toString() + b.length);
		b.add(new Item(b)); Sys.println(b); Sys.println("é🙂" + b.length);
		var c = new StringBuf(); var add = (s:String) -> c.add(s); for (i in 0...100000) add("text "); Sys.println(c.length);
		var any:Dynamic = b; Sys.println(Std.string(any).length); // dynamic-usage-guard: allow the test prints an untyped buffer
	}
}
