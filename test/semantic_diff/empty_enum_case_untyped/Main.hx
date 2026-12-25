enum Option<T> { Some(v:T); None; }
enum Tree<T> { Leaf; Node(v:T); }
class Main {
	static function main() {
		var o:Dynamic = None; // dynamic-usage-guard: allow untyped enum cases are the subject of this test
		var l:Dynamic = Leaf; // dynamic-usage-guard: allow untyped enum cases are the subject of this test
		Sys.println(o); Sys.println(l);
		Sys.println(Std.string(None)); Sys.println("x" + Leaf);
		var arr:Array<Dynamic> = [None, 1, Leaf, Node(3)]; // dynamic-usage-guard: allow untyped enum cases are the subject of this test
		Sys.println(arr);
	}
}
