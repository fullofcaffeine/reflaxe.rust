class Temp {
	public var c:Float;
	public var f(get, set):Float;
	public var id(get, never):String;
	function get_f():Float return c * 2 + 30;
	function set_f(v:Float):Float { c = (v - 30) / 2; return v; }
	function get_id():String return "t" + c;
	public function new(c:Float) this.c = c;
}
class Main {
	static function read<T:{var id(get, never):String;}>(t:T):String return t.id;
	static function warm<T:{var f(get, set):Float;}>(t:T, by:Float):Float { t.f = t.f + by; return t.f; }
	static function all<T:{var id(get, never):String;}>(ts:Array<T>):String return [for (t in ts) t.id].join(",");
	static function main() {
		var t = new Temp(10.5);
		Sys.println(read(t));
		Sys.println(warm(t, 4) + " " + t.c);
		Sys.println(all([t, new Temp(1.5)]));
	}
}
