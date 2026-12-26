import haxe.ds.Option;
abstract Wrapped<T>(Option<T>) from Option<T> { public function isSome():Bool return this != None; }
enum Tree<T> { Leaf; Node(value:T); }
abstract Plant<T>(Tree<T>) from Tree<T> {}
class Main {
	static function main() {
		var option:Wrapped<Int> = Some(5);
		var value:Dynamic = option; // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(value);
		Sys.println(option.isSome());
		var tree:Plant<Int> = Node(3);
		var untyped_:Dynamic = tree; // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(untyped_);
		var trees:Array<Plant<Int>> = [Node(4), Leaf];
		Sys.println(trees);
		var options:Array<Wrapped<Int>> = [Some(6), None];
		Sys.println(options);
		Sys.println("text " + Std.string(trees[0]));
	}
}
