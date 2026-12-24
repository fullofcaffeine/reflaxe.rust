class Main {
	static function make():Dynamic return {id: 4, title: "t"}; // dynamic-usage-guard: allow the test covers reuse of an untyped value
	static function step(d:Dynamic):Dynamic return d; // dynamic-usage-guard: allow the test covers reuse of an untyped value
	static function main() {
		var replay = make();
		Sys.println("id=" + Reflect.field(replay, "id"));
		Sys.println("title=" + Reflect.field(replay, "title"));
		var boxed:Any = {name: "p", count: 4};
		Sys.println("any=" + Std.string(Reflect.field(cast boxed, "name")) + ":" + Std.string(Reflect.field(cast boxed, "count")));
		var fh:{n:Dynamic} = {n: 1}; // dynamic-usage-guard: allow the test covers reuse of an untyped value
		fh.n += step(2); Sys.println(fh.n);
		Sys.println(Reflect.hasField(boxed, "name") + " " + Reflect.fields(cast boxed).length);
		Reflect.setField(cast boxed, "name", "q"); Sys.println(Reflect.field(cast boxed, "name"));
	}
}
