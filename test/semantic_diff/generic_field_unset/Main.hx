enum Mode { Fast; Slow(n:Int); }
class Point { public var x:Int; public function new(x:Int) this.x = x; }
class Slot<T> { public var at(default, set):T; public var count = 0; public function new() {} function set_at(v:T):T { count++; return at = v; } }
class Last<T> { var last:T; var seen = false; public function new() {} public function push(v:T):Bool { var first = !seen; seen = true; last = v; return first; } public function get():T return last; }
class Stack<T> { var items:Array<T> = []; public var top:T = null; public function new() {} public function push(v:T):Stack<T> { items.push(v); top = v; return this; } public function size() return items.length; }
class Named<T> extends Last<T> { public var name:String; public function new(name:String) { super(); this.name = name; } }
class First<T> { public var value:T; public var log = ""; public function new(items:Array<T>) { note("start"); value = items[0]; note("end"); } function note(s:String) log += s; }
class Maybe<T> { public var value:T; public var set:Bool; public function new(set:Bool, make:Void->T) { this.set = set; if (set) value = make(); } }
class Holder<K, V> { public var key:K; public var slot:Last<V>; public function new() slot = new Last(); }
class Main {
	static function build<T>(v:T):Slot<T> { var s = new Slot<T>(); s.at = v; return s; }
	static function main() {
		var i = new Slot<Int>(); i.at = 3; i.at += 4; Sys.println(i.at + " " + i.count);
		var s = new Slot<String>(); Sys.println(s.at); s.at = "text"; Sys.println(s.at);
		var p = new Slot<Point>(); Sys.println(p.at == null); p.at = new Point(5); Sys.println(p.at.x);
		var m = new Slot<Mode>(); m.at = Slow(2); Sys.println(m.at);
		var n = new Slot<Null<Int>>(); Sys.println(n.at); n.at = 1; Sys.println(n.at);
		var a = new Slot<Array<Int>>(); a.at = [1]; a.at.push(2); Sys.println(a.at);
		var f = new Slot<Int->Int>(); f.at = x -> x * 2; Sys.println(f.at(4));
		var r = new Slot<{x:Int}>(); r.at = {x: 6}; Sys.println(r.at.x);
		var l = new Last<Float>(); Sys.println(l.push(1.5) + " " + l.push(2.5) + " " + l.get());
		var st = new Stack<Int>().push(1).push(2); Sys.println(st.top + " " + st.size()); Sys.println(new Stack<String>().top);
		var nm = new Named<Bool>("flag"); nm.push(true); Sys.println(nm.name + nm.get());
		var fi = new First([7, 8]); Sys.println(fi.value + fi.log);
		var mb = new Maybe(true, () -> "made"); Sys.println(mb.value); Sys.println(new Maybe(false, () -> "made").value);
		var h = new Holder<String, Int>(); h.key = "k"; h.slot.push(9); Sys.println(h.key + h.slot.get());
		Sys.println(build("b").at + build(2).at);
	}
}
