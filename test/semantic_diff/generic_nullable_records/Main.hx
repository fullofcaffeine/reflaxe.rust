typedef Get<T> = {function get(i:Int):Null<T>; function put(v:Null<T>):Void;}
class Store<T> { var a:Array<Null<T>> = []; public function new() {} public function get(i:Int):Null<T> return a[i]; public function put(v:Null<T>):Void a.push(v); }
class Main {
	static function two<U>(g:Get<U>, v:Null<U>):Null<U> { g.put(v); g.put(null); return g.get(1) == null ? g.get(0) : null; }
	static function gen<U>(v:Null<U>):Null<U> return two(new Store<U>(), v);
	static function main() {
		var s:Get<String> = new Store<String>(); s.put("a"); s.put(null); Sys.println(s.get(0)); Sys.println(s.get(1)); Sys.println(s.get(5));
		var i:Get<Int> = new Store<Int>(); i.put(4); i.put(null); Sys.println(i.get(0)); Sys.println(i.get(1));
		Sys.println(two(new Store<String>(), "t")); Sys.println(two(new Store<Int>(), 9)); Sys.println(gen("g")); Sys.println(gen((null : Null<String>))); Sys.println(gen(3));
	}
}
