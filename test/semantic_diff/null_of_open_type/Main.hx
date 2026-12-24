// Null in a record whose field type Haxe leaves open.
class Main {
	static function main() {
		var obj:Dynamic = {name: "Ada", nilField: null}; // dynamic-usage-guard: allow the test reads an untyped record
		Sys.println(obj.nilField == null); Sys.println(Reflect.hasField(obj, "nilField")); Sys.println(obj);
		var r = {a: null, b: 1}; Sys.println(r.a == null);
		var t:{a:Null<Int>, b:String} = {a: null, b: null}; Sys.println(t);
	}
}
