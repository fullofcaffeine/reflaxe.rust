import haxe.ds.Option;

// Enum values and enum cases that become ones with untyped values.
enum Many<T> { Two(a:Null<T>, b:T); }
enum Opt<T> { No; Yes(v:T); }
enum Tree<T> { Leaf(v:T); Node(l:Tree<T>, r:Tree<T>); }
enum Items<T> { Bag(l:Array<T>); Empty; }
enum Maybe<T> { Held(v:Null<T>, more:Null<Maybe<T>>); }

class Main {
	static function many(i:Null<Int>):Many<Dynamic> return Two(i, i); // dynamic-usage-guard: allow untyped enum values are the subject
	static function render(o:Option<Dynamic>):String return switch o { case Some(v): "some " + v; case None: "none"; }; // dynamic-usage-guard: allow untyped enum values are the subject
	static function tree(d:Int):Tree<Dynamic> return d == 0 ? Leaf(d) : Node(tree(d - 1), Leaf("x" + d)); // dynamic-usage-guard: allow untyped enum values are the subject
	static function items(k:Int):Items<Dynamic> return k == 0 ? Bag([1, 2]) : Empty; // dynamic-usage-guard: allow untyped enum values are the subject
	static function count(t:Tree<Dynamic>):Int return switch t { case Leaf(_): 1; case Node(l, r): count(l) + count(r); }; // dynamic-usage-guard: allow untyped enum values are the subject
	static function held(m:Maybe<Dynamic>):String return "" + m; // dynamic-usage-guard: allow untyped enum values are the subject
	static function pick(first:Bool, other:Option<Int>):Option<Dynamic> return first ? Some(1) : other; // dynamic-usage-guard: allow untyped enum values are the subject

	static function main() {
		Sys.println(many(4));
		var known:Option<Int> = Some(1);
		Sys.println(render(known) + render(Some("a")) + render(None));
		var kept:Option<Dynamic> = known; // dynamic-usage-guard: allow untyped enum values are the subject
		Sys.println(render(kept) + known);
		var eq:Opt<Dynamic> = Yes(1); // dynamic-usage-guard: allow untyped enum values are the subject
		Sys.println(Type.enumEq(eq, Yes(1)) + " " + Type.enumEq(eq, Yes("1")) + " " + Type.enumEq(eq, No));
		var list:Array<Opt<Dynamic>> = [No]; // dynamic-usage-guard: allow untyped enum values are the subject
		list[0] = Yes(1);
		list.push(Yes("t"));
		Sys.println(list);
		Sys.println(tree(2));
		var typed:Tree<String> = Node(Leaf("a"), Node(Leaf("b"), Leaf("c")));
		Sys.println(count(typed) + " " + typed);
		Sys.println(items(0));
		Sys.println(items(1));
		var inner:Maybe<String> = Held("in", null);
		Sys.println(held(Held("s", inner)) + held(inner));
		Sys.println(render(pick(true, None)) + render(pick(false, Some(7))));
		var mixed:Option<Dynamic> = list.length > 1 ? kept : known; // dynamic-usage-guard: allow untyped enum values are the subject
		Sys.println(render(mixed) + render(switch list.length { case 2: known; case 3: Some(3.5); case _: kept; }));
		var missing:Null<Option<Int>> = null;
		var still:Null<Option<Dynamic>> = missing; // dynamic-usage-guard: allow untyped enum values are the subject
		Sys.println(still == null);
		missing = Some(9);
		still = missing;
		Sys.println(still);
	}
}
