import haxe.ds.GenericStack; import haxe.ds.BalancedTree; import haxe.ds.ObjectMap; import haxe.ds.EnumValueMap;
abstract class Node { static var ids = 0; public final id = ids++; public var parent(default, set):Null<Group>; public function new() {} abstract public function weight():Int; function set_parent(p:Null<Group>):Null<Group> { if (parent == p) return p; parent?.forget(this); parent = p; return p; } public function path():String return (parent == null ? "" : parent.path() + "/") + label(); public function label():String return Type.getClassName(Type.getClass(this)) + id; }
class Leaf extends Node { final w:Int; public function new(w) { super(); this.w = w; } public function weight():Int return w; }
class Group extends Node { final kids:Array<Node> = []; public var length(get, never):Int; inline function get_length() return kids.length; public function new(?first:Array<Node>) { super(); if (first != null) for (k in first) add(k); } public function add(k:Node):Group { k.parent = this; kids.push(k); return this; } @:allow(Node) function forget(k:Node) kids.remove(k); public function weight():Int { var s = 0; for (k in this) s += k.weight(); return s; } public function iterator():Iterator<Node> return kids.iterator(); override function label() return "G" + id; }
class Walk { final stack = new GenericStack<Node>(); public function new(n:Node) stack.add(n); public function hasNext() return !stack.isEmpty(); public function next():Node { var n = stack.pop(); var g = Std.downcast(n, Group); if (g != null) { var l = [for (k in g) k]; l.reverse(); for (k in l) stack.add(k); } return n; } }
class ByLength extends BalancedTree<String, Int> { override function compare(a:String, b:String) return a.length == b.length ? Reflect.compare(a, b) : a.length - b.length; }
enum Key { Num(n:Int); Pair(a:Key, b:Key); }
class Main {
	static function main() {
		var a = new Leaf(3), b = new Leaf(4), inner = new Group([b, new Leaf(5)]); var root = new Group([a, inner]);
		Sys.println(root.weight() + " " + root.length + " " + b.path()); root.add(b); Sys.println(root.weight() + " " + inner.length + " " + b.path());
		Sys.println([for (n in new Walk(root)) n.label()].join(" ")); var seen = new ObjectMap<Node, Int>(); for (n in new Walk(root)) seen.set(n, n.weight()); Sys.println(seen.get(inner) + " " + seen.exists(a) + " " + seen.get(new Leaf(1)));
		var t = new ByLength(); for (i => w in ["pear", "fig", "apple", "kiwi", "fig"]) t.set(w, i); Sys.println([for (k => v in t) k + v].join(",")); t.remove("kiwi"); Sys.println(t.exists("kiwi") + " " + t.get("fig") + " " + [for (k in t.keys()) k].join("<"));
		var m = new EnumValueMap<Key, String>(); m.set(Pair(Num(1), Num(2)), "p12"); m.set(Num(7), "n7"); m.set(Pair(Num(1), Num(2)), "again"); Sys.println(m.get(Pair(Num(1), Num(2))) + m.get(Num(7)) + m.get(Num(8)));
		b.parent = null; Sys.println(root.weight() + " " + (b.parent == null) + " " + b.path());
	}
}
