class Cache<T> {
	final items:Map<Int, T> = [];
	final order:Array<Int> = [];
	public function new() {}
	public function add(id:Int, value:T) { items[id] = value; order.push(id); }
	public function all():Array<T> return [for (i in order) items[i]];
	public function mapped():Array<T> return order.map(i -> items[i]);
	public function built():Array<T> { var out = []; for (i in order) out.push(items.get(i)); return out; }
}
interface Store { function every():Array<Int>; }
class Numbers implements Store {
	final m = [3 => 4];
	public function new() {}
	public function every() return [for (k in m.keys()) m[k]];
}
class Main {
	static function inferred(m:Map<Int, Int>) return [for (i in [1, 2]) m[i]];
	static function pick(m:Map<Int, Int>, ids:Array<Int>):Array<Int> { var out = []; for (i in ids) out.push(m.get(i)); return out; }
	static function mapped(m:Map<Int, Int>, ids:Array<Int>):Array<Int> return ids.map(i -> m[i]);
	static function floats(m:Map<String, Float>, ids:Array<String>):Array<Float> { var out = [for (i in ids) m[i]]; return out; }
	static function names(m:Map<Int, String>, ids:Array<Int>):Array<String> { if (ids.length == 0) return []; var out = [for (i in ids) m[i]]; out.reverse(); return out; }
	static function sum(values:Array<Int>) { var total = 0; for (v in values) total += v; return total; }
	static function optional(values:Array<Int>):Array<Null<Int>> { var out:Array<Null<Int>> = values.copy(); out.push(null); return out; }
	static function flags(ids:Array<Int>):Array<Bool> { var m = [1 => true]; return ids.filter(i -> m.exists(i)).map(i -> m[i]); }
	static function main() {
		var m = [1 => 10, 2 => 20];
		Sys.println(pick(m, [1, 2]));
		Sys.println(mapped(m, [2]));
		Sys.println(floats(["a" => 1.5], ["a"]));
		Sys.println(names([1 => "x", 2 => "y"], [1, 2]));
		Sys.println(sum([1, 2].map(i -> m[i])));
		Sys.println(sum([for (i in [1, 2]) if (m.exists(i)) m[i]]));
		var last = [for (i in [2, 1]) m[i]];
		Sys.println(last.length);
		Sys.println(sum(last));
		var kept = [for (i in [2, 1]) m[i]];
		Sys.println(sum(kept.copy()) + kept.length);
		Sys.println(optional([1]).length);
		Sys.println(flags([1, 3]));
		Sys.println(sum(inferred(m)));
		var s:Store = new Numbers();
		Sys.println(s.every());
		var c = new Cache<String>();
		c.add(4, "four"); c.add(2, "two");
		Sys.println(c.all()); Sys.println(c.mapped()); Sys.println(c.built());
		var n = new Cache<Int>();
		n.add(1, 5);
		Sys.println(n.all()[0] + n.mapped()[0] + n.built()[0]);
	}
}
