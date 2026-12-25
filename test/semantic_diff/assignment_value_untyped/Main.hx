class Box { public var value:Int = 1; public var name:String = "b"; public function new() {} }
class Main {
	static function give(o:Dynamic):Dynamic return o.kept = 3.5; // dynamic-usage-guard: allow the program checks untyped values
	static function typed(o:Dynamic):Int return o.n = 4; // dynamic-usage-guard: allow the program checks untyped values
	static function main() {
		var o:Dynamic = {to: 2, name: "anon"}; // dynamic-usage-guard: allow the program checks untyped values
		var a = (o.to = 11);
		Sys.println(a + " " + o.to);
		var n:Int = (o.to = 12);
		Sys.println(n + 1);
		var s:String = (o.name = "text");
		Sys.println(s.length + s);
		var b = (o.name = null);
		Sys.println(b == null);
		var c:Null<Int> = null;
		var d = (o.to = c);
		Sys.println(d);
		Sys.println(give(o) + " " + typed(o) + " " + o.kept);
		o.x = o.y = 7;
		Sys.println(o.x + o.y);
		var box = new Box();
		var e = (o.box = box);
		box.value = 9;
		Sys.println(e.value);
		var other:Dynamic = box; // dynamic-usage-guard: allow the program checks untyped values
		Sys.println((other.value = 5) + " " + box.value);
		var list:Array<Dynamic> = []; // dynamic-usage-guard: allow the program checks untyped values
		list.push(o.z = "pushed");
		Sys.println(list[0] + o.z);
		if ((o.flag = true)) Sys.println("flag");
	}
}
