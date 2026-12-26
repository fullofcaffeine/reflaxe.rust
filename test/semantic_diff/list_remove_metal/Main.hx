// `List.remove` takes out the first equal element only, from either end of the list.
class Item { public var n:Int; public function new(n:Int) this.n = n; }
class Kid extends Item {}
enum Color { Red; Rgb(r:Int); }
class Main {
	static function check<T>(list:List<T>, v:T):String return list.remove(v) + " " + list.length + " " + list;
	static function main() {
		var ints = new List<Int>();
		for (i in 0...4) { ints.add(i % 3); ints.push(i % 2); }
		Sys.println(ints);
		for (v in [1, 1, 0, 9, 2, 1]) Sys.println(check(ints, v));
		ints.pop(); ints.pop(); ints.add(5);
		Sys.println(check(ints, 5) + check(ints, 5));
		var texts = new List<Null<String>>();
		texts.add("a"); texts.add(null); texts.push("b"); texts.add("a");
		Sys.println(check(texts, null)); Sys.println(check(texts, "a")); Sys.println(check(texts, null));
		var one = new Item(1); var same = new Item(1); var kid = new Kid(2);
		var items = new List<Item>(); items.add(one); items.push(kid);
		Sys.println(items.remove(same)); Sys.println(items.remove(one)); Sys.println(items.first().n); Sys.println(items.remove(kid) + " " + items.isEmpty());
		var floats = new List<Float>(); floats.add(0.5); floats.add(Math.NaN); Sys.println(floats.remove(Math.NaN) + " " + floats.remove(0.5));
		var colors = new List<Color>(); var red = Rgb(2); colors.add(Red); colors.add(red);
		Sys.println(colors.remove(Red) + " " + colors.remove(red) + " " + colors.length);
		var queue = new List<Int>(); for (i in 0...6) queue.add(i); queue.pop(); Sys.println(queue.remove(0) + " " + check(queue, 1));
	}
}
