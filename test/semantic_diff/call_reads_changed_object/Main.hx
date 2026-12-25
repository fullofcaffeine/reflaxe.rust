// A call argument reads an object that the called function changes.
typedef Rec = {x:Int, name:String, ?opt:Int};
class Box { public var v:Int; public var items = [1, 2]; public function new(v) this.v = v; public function put(n:Int) v = n; }
class Main {
	static var total = 1;
	static function bump(r:Rec, v:Int, n:String) { r.x = v; r.name = n; return r.x; }
	static function change(b:Box, v:Int) { b.put(v); b.items.push(v); return b.v; }
	static function bytes(b:haxe.io.Bytes, v:Int) { b.set(0, v); return b.length; }
	static function add(v:Int) { total += v; return total; }
	static function put(m:Map<String, Int>, v:Null<Int>) { m.set("a", v + 1); return m.get("a"); }
	static function dyn(d:Dynamic, v:Int) { d.x = v; return (d.x : Int); } // dynamic-usage-guard: allow a Dynamic argument is the subject
	static function main() {
		var r:Rec = {x: 1, name: "a", opt: 3};
		Sys.println(bump(r, r.x + 1, r.name + "b") + " " + r.name + bump(r, r.opt, r.name));
		var b = new Box(4); Sys.println(change(b, b.v + 1) + " " + change(b, b.items[0]) + " " + change(b, b.items.length));
		b.put(b.v); b.items[b.items.length] = b.items[b.items.length - 1]; Sys.println(b.items);
		var data = haxe.io.Bytes.ofString("abc"); Sys.println(bytes(data, data.get(1)) + bytes(data, data.length) + " " + data.getString(1, bytes(data, 65) - 1) + data.toString());
		Sys.println(add(total) + " " + add(total));
		var m = ["a" => 1]; Sys.println(put(m, m.get("a")) + " " + put(m, m["a"]));
		var d:Dynamic = {x: 5}; Sys.println(dyn(d, d.x + 1)); // dynamic-usage-guard: allow a Dynamic argument is the subject
		var s = new StringBuf(); s.add("x"); s.add(s.toString()); s.add(s.length); Sys.println(s.toString());
	}
}
