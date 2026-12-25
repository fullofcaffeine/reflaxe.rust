// A generic parent interface from a child interface, a generic class with subclasses, and nullable values.
interface Source<T> { function next():Null<T>; }
interface Named { function title():String; }
interface Texts extends Source<String> extends Named {}
interface Pairs<A, B> extends Source<B> { function left():A; }
class Lines implements Texts { var i = 0; final a:Array<String>; public function new(a) this.a = a; public function next():Null<String> return i < a.length ? a[i++] : null; public function title() return "lines"; }
class Cursor<T> implements Source<T> { var items:Array<T>; public function new(items) this.items = items; public function next():Null<T> return items.shift(); }
class Twice<T> extends Cursor<T> { var held:Null<T>; override public function next():Null<T> { if (held != null) { var h = held; held = null; return h; } held = super.next(); return held; } }
class Ints extends Cursor<Int> { override public function next():Null<Int> { var n = super.next(); return n == null ? null : n * 2; } }
class Tagged<X> implements Pairs<String, X> { var x:Null<X>; public function new(x) this.x = x; public function left() return "L"; public function next():Null<X> { var r = x; x = null; return r; } }
class Main {
	static function drain<T>(s:Source<T>):Array<T> { var out = []; var v = s.next(); while (v != null) { out.push(v); v = s.next(); } return out; }
	static function viaPairs<A, B>(p:Pairs<A, B>):Array<B> return drain(p);
	static function maybe(s:Null<Source<Int>>) return s == null ? "none" : "" + s.next();
	static function main() {
		var t:Texts = new Lines(["a", "b"]); Sys.println(drain(t).join(",")); var n:Named = t; Sys.println(n.title());
		var c:Cursor<Int> = new Ints([1, 2]); Sys.println(drain(c)); c = new Twice([7, 8]); Sys.println(drain(c));
		var all:Array<Cursor<Int>> = [new Cursor([5]), new Ints([6]), new Twice([7])]; var sources:Array<Source<Int>> = [for (x in all) x]; for (s in sources) Sys.println(drain(s));
		var none:Null<Cursor<Int>> = null; Sys.println(maybe(none)); Sys.println(maybe(all.length > 0 ? new Ints([4]) : none)); none = new Ints([9]); Sys.println(maybe(none));
		Sys.println(viaPairs(new Tagged(3))); var p:Pairs<String, String> = new Tagged("z"); Sys.println(p.left() + drain(p));
	}
}
