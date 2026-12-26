class Slot<T> { public var maybe:Null<T>; public var at(default, set):T; public function new(first:T) @:bypassAccessor this.at = first; function set_at(v:T):T return at = v; public function put(v:Null<T>) maybe = v; public function both(a:T, ?b:T):Array<Null<T>> return [a, b]; }
class Sub<T> extends Slot<T> {}
class Main {
	static function id<T>(v:T):T return v;
	static function main() {
		var s = new Slot<Any>(0); s.maybe = "a"; Sys.println(s.maybe); s.maybe = 4; Sys.println(s.maybe); s.maybe = null; Sys.println(s.maybe);
		s.at = "prop"; Sys.println(s.at); s.put(2.5); Sys.println(s.maybe); s.put(null); Sys.println(s.maybe == null); Sys.println(s.both(1, "x").length);
		var k = new Sub<Any>(0); k.maybe = "kid"; k.at = 9; Sys.println(k.maybe); Sys.println(k.at);
		var base:Slot<Any> = k; base.at = [1]; base.maybe = true; Sys.println(k.at); Sys.println(k.maybe);
		var a:Any = id("t"); Sys.println(a); var m = new Map<String, Any>(); m["q"] = 1; m["r"] = "two"; Sys.println(m["q"]); Sys.println(m["r"]);
		var text = "kept"; s.maybe = text; s.at = text; Sys.println(text);
	}
}
