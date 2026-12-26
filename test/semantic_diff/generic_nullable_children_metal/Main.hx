class Root<T> { public var list:Array<Null<T>> = []; public function new() {} public function put(x:Null<T>) list.push(x); public function firstNull():Int return list.indexOf(null); public function at(i:Int):Null<T> return list[i]; }
class Leaf extends Root<String> { override function put(x:Null<String>) super.put(x == null ? "-" : x + "!"); }
class Rows<K> extends Root<Array<K>> { public function total():Int { var n = 0; for (r in list) if (r != null) n += r.length; return n; } override function at(i:Int):Null<Array<K>> { var r = super.at(i); return r == null ? [] : r; } }
class Shelf<T> { var xs:Array<T> = []; public function new() {} public function add(x:T) { xs.push(x); return this; } public function count(f:Null<T>->Bool):Int { var n = 0; for (x in xs) if (f(x)) n++; return n; } }
class Ints extends Shelf<Null<Int>> { override function count(f:Null<Int>->Bool):Int return 100 + super.count(f); }
class Texts extends Shelf<Null<String>> { public function nulls():Int return count(x -> x == null); }
class Main {
	static function size<T>(r:Root<T>):Int return r.list.length + r.firstNull();
	static function main() {
		var l = new Leaf(); l.put("a"); l.put(null); l.list.push(null); Sys.println(l.list); Sys.println(l.at(0)); Sys.println(l.at(2)); Sys.println(size(l));
		var r = new Rows<Int>(); r.put([1, 2]); r.put(null); Sys.println(r.total()); Sys.println(r.at(0)); Sys.println(r.at(1)); Sys.println(size(r));
		var b:Root<String> = l; b.put("via"); Sys.println(b.list.length); Sys.println(l.list[3]);
		var i = new Ints(); i.add(1); i.add(null); Sys.println(i.count(x -> x == null)); var s:Shelf<Null<Int>> = i; Sys.println(s.count(x -> x == 1));
		var t = new Texts(); t.add("x"); t.add(null); Sys.println(t.nulls()); Sys.println(new Shelf<String>().add("k").count(x -> x == "k")); Sys.println(new Shelf<Int>().add(4).count(x -> x == 4));
	}
}
