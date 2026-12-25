// The parts of untyped_enum_values that metal accepts.
enum Opt<T> { No; Yes(v:T); }
enum Tree<T> { Leaf(v:T); Node(l:Tree<T>, r:Tree<T>); }
enum Items<T> { Bag(l:Array<T>); }
class Main {
	static function render(o:Opt<Dynamic>):String return "" + o; // dynamic-usage-guard: allow untyped enum values are the subject
	static function tree(d:Int):Tree<Dynamic> return d == 0 ? Leaf(d) : Node(tree(d - 1), Leaf("x" + d)); // dynamic-usage-guard: allow untyped enum values are the subject
	static function items(k:Int):Items<Dynamic> return Bag([k, 2]); // dynamic-usage-guard: allow untyped enum values are the subject
	static function show(t:Tree<Dynamic>):String return "" + t; // dynamic-usage-guard: allow untyped enum values are the subject
	static function main() {
		var known:Opt<Int> = Yes(1);
		var none:Opt<Int> = No;
		trace(render(known) + render(Yes("a")) + render(none));
		var kept:Opt<Dynamic> = known; // dynamic-usage-guard: allow untyped enum values are the subject
		trace(render(kept) + known);
		trace(tree(2));
		var typed:Tree<String> = Node(Leaf("a"), Node(Leaf("b"), Leaf("c")));
		trace(show(typed) + " " + typed);
		trace(items(4));
	}
}
