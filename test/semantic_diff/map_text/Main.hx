/** Hashes by its number. **/
class Key {
	public var id:Int;

	public function new(id:Int)
		this.id = id;

	public function hashCode():Int
		return id;

	public function toString():String
		return "K" + id;
}

enum Shape {
	Circle(radius:Int);
	Path(points:Array<Int>, next:Shape);
	Empty;
}

/** A map inside a generic class asks nothing of `T`. **/
class Box<T> {
	public var held:Map<String, T> = new Map();

	public function new() {}

	public function put(key:String, value:T):Box<T> {
		held.set(key, value);
		return this;
	}

	public function show():String
		return held.toString();
}

/** Maps print as Haxe prints them, wherever the text is asked for (haxe_rust-c16d, haxe_rust-eiyu). **/
class Main {
	static function text<K, V>(map:Map<K, V>):String
		return map.toString();

	static function count<V>(map:Map<String, V>):Int {
		var found = 0;
		for (key in map.keys())
			if (map.exists(key))
				found++;
		return found;
	}

	static function main():Void {
		Sys.println([3 => "x"]);
		Sys.println(["a" => 1.5].toString());
		Sys.println([new Key(1) => Circle(2)]);
		Sys.println(["n" => [1, 2]]);
		Sys.println([Circle(1) => "round"]);

		var maybe:Map<String, Null<Int>> = ["z" => null];
		Sys.println(maybe + "!");
		for (key => value in maybe)
			Sys.println(key + (value == null ? " has no value" : " has one"));

		var shapes = [Empty => 3, Path([1, 2], Empty) => 2, Path([1], Empty) => 1, Circle(4) => 0];
		for (key => value in shapes)
			Sys.println(Std.string(key) + " " + value);
		Sys.println(shapes.get(Path([1, 2], Empty)) + " " + shapes.exists(Path([1, 2], Circle(1))) + " " + shapes.remove(Circle(4)) + " " + shapes.exists(Circle(4)));

		var none = new Map<Int, Bool>();
		Sys.println(none);
		var missing:Map<String, Int> = null;
		Sys.println(Std.string(missing));

		Sys.println(new Box<Key>().put("k", new Key(7)).show());
		Sys.println(text(["q" => Empty]) + " " + text([5 => "five"]) + " " + count(["a" => 1, "b" => 2]));

		var held:Dynamic = ["held" => 1]; // dynamic-usage-guard: allow the test is about a map in an untyped value
		Sys.println(held);

		var nested = ["m" => [1 => true]];
		Sys.println(nested);
		Sys.println(Std.string(nested));

		var hashed = new haxe.ds.HashMap<Key, String>();
		hashed.set(new Key(4), "four");
		for (key => value in hashed)
			Sys.println(key + "=" + value);
		Sys.println(hashed.get(new Key(4)));
	}
}
