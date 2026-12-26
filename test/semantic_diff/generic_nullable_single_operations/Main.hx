/** Each operation on the elements of an `Array<Null<T>>` works, also when it is the only one that its class uses. **/
class Ops0<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); items.push(null); }
	public function j():String return items.join(",");
}
class Part0 { 	public static function run() { Sys.println(new Ops0("a").j()); Sys.println(new Ops0(1).j()); }
}
class Ops1<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); items.push(null); }
	public function j():String return items.toString();
}
class Part1 { 	public static function run() { Sys.println(new Ops1("a").j()); Sys.println(new Ops1(1).j()); }
}
class Ops2<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); items.push(null); }
	public function j():String { items.resize(3); return "" + items.length + (items[2] == null); };
}
class Part2 { 	public static function run() { Sys.println(new Ops2("a").j()); Sys.println(new Ops2(1).j()); }
}
class P { public var n:Int; public function new(n:Int) this.n = n; public function toString() return "P" + n; }
class Ops3<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); items.push(null); }
	public function o18():String return Std.string(items);
}
class Part3 { 	public static function run() { Sys.println(new Ops3("a").o18()); Sys.println(new Ops3(1).o18()); Sys.println(new Ops3(new P(1)).o18()); Sys.println(new Ops3([1]).o18()); Sys.println(new Ops3(1.5).o18()); }
}
class Ops4<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); items.push(null); }
	public function o35():String { var f = items.push; f(null); var r = "" + items.length; items.pop(); return r; }
}
class Part4 { 	public static function run() { Sys.println(new Ops4("a").o35()); Sys.println(new Ops4(1).o35()); }
}
class Ops5<T> {
	var x:T;
	var keep:Array<Null<T>> = [];
	function tx(v:Null<T>):String return v == null ? "null" : Std.string(v);
	public function new(x:T) { this.x = x; keep.push(x); }
	public function o20():String { var o:haxe.ds.Option<Null<T>> = Some(x); return switch o { case Some(v): tx(v); case None: "none"; } }
	public function o21():String { var o:haxe.ds.Option<Null<T>> = Some(null); return switch o { case Some(v): tx(v); case None: "none"; } }
}
class Part5 { 	public static function run() { var a = new Ops5("a"); Sys.println(a.o20() + a.o21()); var b = new Ops5(1); Sys.println(b.o20() + b.o21()); }
}
class Ops6<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); }
	public function o21():String { var v = items.pop(); items.push(v); return Std.string(v); }
}
class Part6 { 	public static function run() { Sys.println(new Ops6("a").o21()); Sys.println(new Ops6(1).o21()); }
}
class Root<T> {
	var xs:Array<Null<T>>;
	public function new() xs = [];
	public function add(x:Null<T>):Void xs.push(x);
	public function get(i:Int):Null<T> return xs[i];
}
class Kid<U> extends Root<U> {
	var extra:Array<Null<U>>;
	public function new() { super(); extra = []; }
	override public function add(x:Null<U>):Void { super.add(x); extra.push(x); extra.push(null); }
	public function ex(i:Int):Null<U> return extra[i];
}
class Part7 {
	static function t<T>(v:Null<T>):String return v == null ? "null" : Std.string(v);
		public static function run() {
		var k = new Kid<String>(); k.add("a"); k.add(null); Sys.println(t(k.get(0)) + t(k.get(1)) + t(k.ex(0)) + t(k.ex(1)));
		var i = new Kid<Int>(); i.add(1); i.add(null); Sys.println(t(i.get(0)) + t(i.get(1)) + t(i.ex(0)) + t(i.ex(1)));
	}
}
class Main {
	static function main() {
		Part0.run();
		Part1.run();
		Part2.run();
		Part3.run();
		Part4.run();
		Part5.run();
		Part6.run();
		Part7.run();
	}
}
