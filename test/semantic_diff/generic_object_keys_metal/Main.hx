import haxe.ds.ObjectMap;

// Generic code that keeps objects as map keys.
interface Named {
	function name():String;
}

class Item implements Named {
	final n:String;

	public function new(n:String) this.n = n;

	public function name():String return n;
}

class Big extends Item {
	override public function name():String return n.toUpperCase();
}

class Cache<K:{}, V> {
	final values = new ObjectMap<K, V>();
	final make:K->V;

	public var hits = 0;

	public function new(make:K->V) this.make = make;

	public function get(key:K):V {
		if (values.exists(key)) {
			hits++;
			return values.get(key);
		}
		var value = make(key);
		values.set(key, value);
		return value;
	}
}

class Holder<T:{}> {
	public final cache:Cache<T, Int>;

	var next = 0;

	public function new() cache = new Cache(_ -> ++next);

	public function id(value:T):Int return cache.get(value);
}

class ItemHolder extends Holder<Item> {}

class Graph<N:{}> {
	final edges:Map<N, Array<N>> = [];

	public function new() {}

	public function link(a:N, b:N):Void {
		if (!edges.exists(a))
			edges.set(a, []);
		edges.get(a).push(b);
	}

	public function reach(from:N):Int {
		var seen = new ObjectMap<N, Bool>();
		var todo = [from];
		while (todo.length > 0) {
			var at = todo.pop();
			if (seen.exists(at))
				continue;
			seen.set(at, true);
			for (next in (edges.exists(at) ? edges.get(at) : []))
				todo.push(next);
		}
		return [for (_ in seen.keys()) 1].length;
	}
}

class Main {
	static function distinct<T:{}>(all:Array<T>):Int {
		var seen = new ObjectMap<T, Bool>();
		for (one in all)
			seen.set(one, true);
		var count = 0;
		for (_ in seen)
			count++;
		return count;
	}

	static function through<T:{}>(all:Array<T>):Int return distinct(all) + distinct(all.concat(all));

	static function main() {
		var a = new Item("a");
		var b:Item = new Big("b");
		var cache = new Cache((item:Item) -> item.name());
		Sys.println(cache.get(a) + cache.get(b) + cache.get(a) + cache.hits);
		var named:Named = b;
		var byName = new Cache((one:Named) -> one.name().length);
		Sys.println(byName.get(named) + byName.get(a) + byName.get(b) + " " + byName.hits);
		var holder = new Holder<Item>();
		Sys.println(holder.id(a) + " " + holder.id(b) + " " + holder.id(a));
		var items = new ItemHolder();
		Sys.println(items.id(b) + " " + items.id(b) + " " + items.id(new Item("a")));
		Sys.println(distinct([a, b, a, new Item("a")]) + " " + through([a, b]));
		var lists = [[1], [1]];
		Sys.println(distinct(lists.concat([lists[0]])));
		var graph = new Graph<Item>();
		var c = new Item("c");
		graph.link(a, b);
		graph.link(b, c);
		graph.link(c, a);
		Sys.println(graph.reach(a) + " " + graph.reach(new Item("d")));
	}
}
