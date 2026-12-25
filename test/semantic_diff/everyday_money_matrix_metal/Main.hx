using StringTools;
using Main.TextTools;
using Lambda;

// Abstracts, extension methods and properties working together.
abstract Money(Int) {
	inline function new(cents:Int) this = cents;
	@:from public static function fromFloat(v:Float):Money return new Money(Math.round(v * 100));
	@:from static function fromText(s:String):Money return fromFloat(Std.parseFloat(s.replace("$", "")));
	@:op(A + B) static function add(a:Money, b:Money):Money return new Money(a.cents() + b.cents());
	@:op(A - B) static function sub(a:Money, b:Money):Money return new Money(a.cents() - b.cents());
	@:op(A * B) @:commutative static function times(a:Money, n:Int):Money return new Money(a.cents() * n);
	@:op(A > B) static function more(a:Money, b:Money):Bool return a.cents() > b.cents();
	@:op(-A) static function negate(a:Money):Money return new Money(-a.cents());
	public inline function cents():Int return this;
	@:to public function toString():String { var c = this < 0 ? -this : this; return (this < 0 ? "-" : "") + "$" + Std.int(c / 100) + "." + Std.string(c % 100).lpad("0", 2); }
}
abstract Matrix(Array<Array<Float>>) from Array<Array<Float>> {
	public var rows(get, never):Int;
	public var cols(get, never):Int;
	inline function get_rows() return this.length;
	inline function get_cols() return this[0].length;
	@:arrayAccess inline function row(i:Int):Array<Float> return this[i];
	@:op(A * B) static function mul(a:Matrix, b:Matrix):Matrix return [for (r in 0...a.rows) [for (c in 0...b.cols) { var sum = 0.0; for (k in 0...a.cols) sum += a[r][k] * b[k][c]; sum; }]];
	public function transposed():Matrix return [for (c in 0...cols) [for (r in 0...rows) this[r][c]]];
	@:to function toText():String return this.map(r -> r.join(" ")).join(" / ");
}
enum abstract Level(Int) to Int {
	var Low = 1; var Mid = 5; var High = 9;
	@:op(A < B) static function lt(a:Level, b:Level):Bool;
	public static function parse(s:String):Null<Level> return switch s.toLowerCase() { case "low": Low; case "mid": Mid; case "high": High; case _: null; };
	public function label():String return switch (cast this : Level) { case Low: "low"; case Mid: "mid"; case High: "high"; };
}
class TextTools {
	public static function wrap(s:String, width:Int):Array<String> {
		var lines = [], line = "";
		for (word in s.split(" ")) {
			if (line.length > 0 && line.length + 1 + word.length > width) { lines.push(line); line = ""; }
			line += (line == "" ? "" : " ") + word;
		}
		if (line != "") lines.push(line);
		return lines;
	}
	public static function title(s:String):String return s.split(" ").map(w -> w.charAt(0).toUpperCase() + w.substr(1)).join(" ");
	public static function counted<T>(items:Iterable<T>, f:T->Bool):Int { var n = 0; for (i in items) if (f(i)) n++; return n; }
}
class Item {
	public var name(default, null):String;
	public var price(default, set):Money;
	public var changes(default, null) = 0;
	public function new(name:String, price:Money) { this.name = name; @:bypassAccessor this.price = price; }
	function set_price(v:Money):Money { if (v > price) changes++; return price = v; }
}
class Main {
	static function main() {
		var a:Money = 12.5, b:Money = "$3.05";
		Sys.println(a + b); Sys.println(a - b * 5); Sys.println(3 * b); Sys.println(-a); Sys.println(a > b);
		var total = [a, b, b].fold((m, sum:Money) -> sum + m, (0.0 : Money));
		Sys.println("total " + total);
		var m:Matrix = [[1, 2], [3, 4], [5, 6]];
		Sys.println(m.rows + "x" + m.cols + " " + (m * m.transposed() : String));
		var text:String = m.transposed(); Sys.println(text);
		for (s in ["low", "HIGH", "none"]) { var l = Level.parse(s); Sys.println(l == null ? s + "?" : l.label() + "=" + (l : Int)); }
		Sys.println(Level.Low < Level.High);
		Sys.println("the quick brown fox jumps over the lazy dog".title().wrap(12).join("|"));
		Sys.println([1, 2, 3, 4].counted(n -> n % 2 == 0) + " " + "a,b,,c".split(",").counted(s -> s == ""));
		var item = new Item("tea", 2.0); item.price = 2.5; item.price = "$1.99"; item.price = item.price + item.price;
		Sys.println(item.name + " " + item.price + " " + item.changes);
	}
}
