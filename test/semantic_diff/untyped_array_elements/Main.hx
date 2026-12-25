class Main {
	static function show(l:Array<Dynamic>):String return l.length + ":" + l; // dynamic-usage-guard: allow untyped elements are the subject
	static function main() {
		var a = [1, 2];
		Sys.println(show(a.copy()));
		Sys.println(show(["x", "y"].map(s -> s + "!")));
		var fresh:Array<Dynamic> = a.map(v -> v * 2); // dynamic-usage-guard: allow untyped elements are the subject
		Sys.println(fresh);
		More.run();
	}
}
enum Shape { Dot; Line(n:Int); }
class More {
	static function open<T>(a:T, b:T):Array<Dynamic> return [a, b].map(v -> v); // dynamic-usage-guard: allow untyped elements are the subject
	public static function run():Void {
		Sys.println("" + open(1, 2) + open("a", "b") + open(Dot, Line(2)));
		var texts:Array<Dynamic> = [for (i in 0...3) if (i > 0) "n" + i]; // dynamic-usage-guard: allow untyped elements are the subject
		texts.push(4);
		Sys.println(texts);
		var names = new Map<String, Array<Dynamic>>(); // dynamic-usage-guard: allow untyped elements are the subject
		names["k"] = "a,b".split(",");
		Sys.println(names["k"]);
	}
}
