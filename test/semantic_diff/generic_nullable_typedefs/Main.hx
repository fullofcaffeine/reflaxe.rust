import haxe.ds.Vector;
typedef Test<T> = Null<T>->Bool;
typedef Src<T> = {function next():Null<T>; function hasNext():Bool;}
abstract Bag<T>(Array<T>) from Array<T> { public function get(i:Int):Null<T> return this[i]; public function add(x:T) this.push(x); public var length(get, never):Int; inline function get_length() return this.length; }
class It<T> { var a:Array<Null<T>>; var i = 0; public function new(a) this.a = a; public function hasNext() return i < a.length; public function next():Null<T> return a[i++]; }
class Main {
	static function check<U>(t:Test<U>, v:Null<U>) return t(v) && !t(null);
	static function bag<U>(b:Bag<Null<U>>, x:Null<U>):Int { b.add(x); b.add(null); var n = 0; for (i in 0...b.length) if (b.get(i) == null) n++; return n * 10 + b.length; }
	static function vec<U>(x:Null<U>):Vector<Null<U>> { var v = new Vector<Null<U>>(3); v[1] = x; return v; }
	static function run<U>(s:Src<U>):Int { var n = 0; while (s.hasNext()) if (s.next() == null) n++; return n; }
	static function own<U>(a:Array<Null<U>>):Int return run(new It(a));
	static function each<U>(a:Array<Null<U>>, f:(Null<U>, Int) -> Void) { var i = 0; for (x in new It(a)) f(x, i++); }
	static function deep<U>(m:Map<Int, Array<Null<U>>>, k:Int):Null<U> { var a = m[k]; return a == null ? null : a[0]; }
	static function pair<A, B>(a:Null<A>, b:Null<B>):{fst:Array<Null<A>>, snd:Array<Null<B>>} return {fst: [a], snd: [b]};
	static function main() {
		Sys.println(check(s -> s == "a", "a")); Sys.println(check(s -> s == 1, 1)); Sys.println(bag(["a"], "b")); Sys.println(bag([1, null], 2));
		var v = vec("m"); Sys.println(v[0] + v[1]); Sys.println(vec(4)[1]); Sys.println(run(new It(["a", null]))); Sys.println(own([1, null, null]));
		each(["a", null], (x, i) -> Sys.println("" + x + i)); each([7, null], (x, i) -> Sys.println(x + ":" + i));
		Sys.println(deep([1 => ["z"]], 1)); Sys.println(deep([1 => [null, "z"]], 1)); Sys.println(deep([1 => [5]], 2)); var p = pair("l", 2); Sys.println(p.fst + "" + p.snd); Sys.println(pair(1, (null : Null<String>)).snd);
	}
}
