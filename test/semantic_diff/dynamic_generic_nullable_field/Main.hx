class Wrap<T> {
	public var value:T;
	public var other:Null<T> = null;
	public function new(v:T) value = v;
}
/** Untyped code writes a nullable field of a generic class, which is all that needs its conversion here. **/
class Main {
	static function main() {
		var all:Array<Dynamic> = [new Wrap(2), "x"]; // dynamic-usage-guard: allow the test is about untyped values
		Sys.println(all.length);
		var parsed:Dynamic = haxe.Json.parse('{"other": 1}'); // dynamic-usage-guard: allow the test is about untyped values
		parsed.other = 2;
		Sys.println(parsed.other);
		var typed = new Wrap(4);
		var untypedWrap:Dynamic = typed; // dynamic-usage-guard: allow the test is about untyped values
		untypedWrap.other = 6;
		Sys.println(typed.other);
		untypedWrap.other = null;
		Sys.println(typed.other);
	}
}
