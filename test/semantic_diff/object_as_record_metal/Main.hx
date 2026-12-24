typedef View = {var n:Int; var ?label:String;}
typedef Linked = {var n:Int; var ?link:Linked;}
class C { public var n:Int = 1; public var text = "t"; public function new() {} public function twice():Int return n * 2; }
class Present extends C { public var label:Null<String> = null; public function new() super(); }
class Cell<T> { public var value:T; public function new(value:T) this.value = value; }
interface Parent<T> { function f(x:T):T; }
interface Child extends Parent<Int> {}
class Concrete implements Child { public function new() {} public function f(x:Int):Int return x + 1; }
class Point { public final x:Int; public function new(x) this.x = x; } class Ent { public var pos:Point; public function new(p) pos = p; }
/** A class instance used through a record type stays the same object: writes go both ways (haxe_rust-xd1s). **/
class Main {
	static function bump(v:{n:Int}) v.n += 10;
	static function wrap<T>(v:T):{value:T} return new Cell(v);
	static function selfLink() {
		var record:Linked = {n: 1};
		record.link = record;
		record.link.n = 2;
		Sys.println(record.n + " " + (record.link == record));
		linkTo(record, record);
		Sys.println(record.link.link.n);
	}
	static function linkTo<T:Linked>(record:Linked, target:T) record.link = target;
	static function main() {
		selfLink();
		var c = new C();
		var v:{n:Int} = c;
		v.n = 5; Sys.println(c.n); c.n = 7; Sys.println(v.n); bump(c); Sys.println(c.n);
		var m:{var n:Int; function twice():Int;} = c;
		m.n = 3; Sys.println(m.twice() + " " + c.n);
		var erased:Dynamic = new C(); // dynamic-usage-guard: allow the test reads an untyped object through a record type
		var view:View = erased;
		view.n = 9; Sys.println(erased.n);
		var present:View = new Present();
		present.label = "set"; Sys.println(present.label);
		var source = new Cell<Null<String>>(null); var sv:{value:Null<String>} = source;
		var observed:Dynamic = sv.value; Sys.println(observed == null); // dynamic-usage-guard: allow the test reads an untyped object through a record type
		Sys.println(wrap(4).value + 1); Sys.println(wrap("x").value);
		var back:Dynamic = v; Sys.println(back == c); Sys.println(Std.isOfType(back, C)); // dynamic-usage-guard: allow the test reads an untyped object through a record type
		var en = new Ent(new Point(4)); var ev:{pos:Point} = en; Sys.println(ev.pos.x); ev.pos = new Point(6); Sys.println(en.pos.x); var ed:Dynamic = en; var ew:{pos:Point} = ed; Sys.println(ew.pos.x); // dynamic-usage-guard: allow the test reads an untyped object through a record type
		var instance:Child = new Concrete(); var live:{function f(x:Int):Int;} = instance; Sys.println(live.f(4));
		var list:Array<{n:Int}> = [c, new Present(), {n: 40}]; var sum = 0; for (e in list) sum += e.n; Sys.println(sum);
	}
}
