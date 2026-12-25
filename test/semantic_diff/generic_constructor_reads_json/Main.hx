// A generic class fills its fields from parsed JSON in its constructor, after a local variable.
class Conf<T> {
	public var value:T; public var fallback:Null<T>; public var all:Array<T>; public var name:String;
	public function new(text:String, name:String) {
		var data:Dynamic = haxe.Json.parse(text); // dynamic-usage-guard: allow JSON parsing returns Dynamic
		value = data.value; fallback = data.fallback; all = data.all; this.name = name;
	}
	public function best():T return fallback != null ? fallback : value;
}
class Last<T> { public var log = ["made"]; public var seen:Array<T> = []; public var last:T; public var size:Int; public function new(xs:Array<T>) { var copy = xs.copy(); copy.reverse(); var first = copy[0]; last = first; size = copy.length; copy.push(first); seen.push(first); } }
class Main { static function main() {
	var c = new Conf<Int>('{"value":1,"fallback":null,"all":[1,2]}', "c"); Sys.println((c.value + 1) + " " + c.fallback + " " + c.best() + " " + c.all + " " + c.all[1] * 2 + c.name);
	var s = new Conf<String>('{"value":"v","fallback":"f","all":["a"]}', "s"); Sys.println(s.value.length + " " + s.fallback + " " + s.best() + " " + s.all.join(","));
	var f = new Conf<Float>('{"value":2,"all":[1,2.5]}', "f"); Sys.println(f.value / 4 + " " + f.fallback + " " + f.best() + " " + (f.all[0] + f.all[1]));
	var l = new Last(["a", "b"]); Sys.println(l.last + l.size + l.seen + l.log); Sys.println(new Last([1, 7]).last + 1);
} }
