// Reflect on values of any type, sorted maps with enum keys, and Std and Reflect functions used as values.
import haxe.ds.BalancedTree;
import haxe.ds.EnumValueMap;

enum Key { Named(name:String); Number(n:Int, half:Float); Nested(k:Key); Empty; }
enum Color { Red; Green; Blue; }
class Pet { public var age = 1; public function new() {} }
class Cat extends Pet { public var lives = 9; }

class Main {
	static function sorted<T>(items:Array<T>):Array<T> { var copy = items.copy(); copy.sort(Reflect.compare); return copy; }
	static function smaller<T>(a:T, b:T):T return Reflect.compare(a, b) <= 0 ? a : b;
	static function same<T>(a:T, b:T):Int return Reflect.compare(a, b);
	static function main() {
		Sys.println([Reflect.compare(1, 2), Reflect.compare("b", "a"), Reflect.compare(1.5, 1), Reflect.compare(true, false)].join(","));
		Sys.println(sorted([3, 1, 2]).join(",") + " " + sorted(["pear", "apple"]).join(","));
		Sys.println(smaller("x", "y") + smaller(4, 3) + smaller(1.5, 2.5));
		var p = new Pet();
		Sys.println(same(p, p) + " " + same((null : Pet), (null : Pet)));
		var names = ["b", "c", "a"]; names.sort(Reflect.compare); Sys.println(names.join(""));
		var tree = new BalancedTree<String, Int>();
		for (i => n in ["m", "c", "x", "a"]) tree.set(n, i);
		tree.remove("c"); tree.set("a", 9);
		for (k => v in tree) Sys.println(k + "=" + v);
		Sys.println(tree.exists("x") + " " + tree.exists("c") + " " + tree.get("m") + " " + tree.get("none"));
		var colors = [Blue => 3, Red => 1];
		colors.set(Green, 2); colors.set(Red, 10);
		Sys.println([for (k => v in colors) Std.string(k) + v].join(" "));
		var m = new EnumValueMap<Key, String>();
		m.set(Named("z"), "z"); m.set(Named("a"), "a"); m.set(Number(2, 0.5), "two"); m.set(Nested(Named("q")), "q"); m.set(Empty, "-");
		Sys.println(m.get(Named("a")) + m.get(Number(2, 0.5)) + m.get(Nested(Named("q"))) + m.get(Empty) + m.get(Number(2, 1.5)) + m.exists(Nested(Empty)));
		Sys.println(m.remove(Named("z")) + " " + m.remove(Named("z")) + " " + [for (v in m) v].length);
		var text = [1, 2, 3].map(Std.string); Sys.println(text.join("-"));
		Sys.println(["1", "x", "3"].map(Std.parseInt).join("-"));
		var parse = Std.parseFloat; Sys.println(parse("2.5") * 2);
		var cat = new Cat(); var pet:Pet = cat;
		Sys.println(Reflect.field(pet, "lives") + " " + Reflect.field(cat, "age") + " " + Reflect.field(pet, "missing"));
		Reflect.setField(pet, "lives", 7); Sys.println(cat.lives);
		Sys.println(Reflect.hasField({a: 1}, "a" + "") + " " + Reflect.hasField({a: 1}, "b" + ""));
		Sys.println(Reflect.field({a: 1}, "b") + " " + Reflect.field("text", "length"));
	}
}
