typedef Config = {name:String, tags:Array<String>}
class Store<T> { var data:Dynamic; public function new(d:Dynamic) data = d; public function get():T return data; public function or(other:T):T { var v:Null<T> = data; return v == null ? other : v; } } // dynamic-usage-guard: allow an untyped value given to a type parameter is the subject of this test
/** An untyped value returned as a type parameter (haxe_rust-9lwp). **/
class Main {
	static function load<T>(text:String):T return haxe.Json.parse(text);
	static function all<T>(text:String):Array<T> return haxe.Json.parse(text);
	static function pick<T>(d:Dynamic, name:String):T return Reflect.field(d, name); // dynamic-usage-guard: allow an untyped value given to a type parameter is the subject of this test
	static function main() {
		var c:Config = load('{"name":"a","tags":["x","y"]}');
		Sys.println(c.name + " " + c.tags.length);
		var n:Int = load("3"); Sys.println(n + 1);
		var f:Float = load("3"); Sys.println(f / 2);
		var s:String = load('"text"'); Sys.println(s);
		var list:Array<Int> = load("[1,2]"); list.push(3); Sys.println(list.join(","));
		var configs:Array<Config> = load('[{"name":"b","tags":["z"]}]'); Sys.println(configs[0].tags[0]);
		var rows:Array<Array<Float>> = all("[[1,2.5],[]]"); Sys.println(rows[0][0] + rows[0][1]); var names:Array<String> = all("[]"); Sys.println(names.length);
		var tags:Array<String> = pick({tags: ["q"]}, "tags"); Sys.println(tags[0]);
		var missing:Null<Int> = pick({}, "n"); Sys.println(missing == null);
		Sys.println(new Store<Int>(4).get() + 1); Sys.println(new Store<String>(null).or("other"));
	}
}
