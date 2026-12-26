import haxe.ds.EnumValueMap; import haxe.ds.Option;
enum Tree<T> { Leaf; Node(v:T, kids:Array<Tree<T>>); Pair(a:Null<T>, b:Option<T>); }
enum Act<T> { Run(f:T->Void); Val(v:T); }
class P { public final n:Int; public function new(n) this.n = n; public function toString() return 'P$n'; }
class Main {
	static function args<T>(t:Tree<T>):String return Type.enumParameters(t).join("|");
	static function wrap<T>(v:T):Option<T> return Some(v);
	static function first<T>(v:Array<T>):Option<T> return v.length == 0 ? None : Some(v[0]);
	static function main() {
		Sys.println(args(Node(1, [Leaf, Node(2, [])]))); Sys.println(args(Pair("a", Some("b")))); Sys.println(args(Pair(null, (None : Option<String>)))); Sys.println(Type.enumParameters(wrap(new P(4)))[0]); Sys.println(Type.enumParameters(wrap([1.5, 2]))[0]); Sys.println(Type.enumParameters(first([Leaf, Node(1, [])])).length);
		Sys.println(Type.enumParameters(Val(3))[0]); Sys.println(Type.enumParameters(wrap({a: 1}))[0].a); Sys.println(Type.enumParameters(wrap(wrap(5)))[0]);
		var f = wrap((x:Int) -> x + 1); switch f { case Some(g): Sys.println(g(2)); case None: }
		var m = new EnumValueMap<Tree<Int>, String>(); m.set(Node(1, [Leaf]), "n1"); m.set(Node(1, []), "n0"); m.set(Leaf, "leaf"); m.set(Pair(null, Some(2)), "p"); Sys.println(m.get(Node(1, [Leaf])) + m.get(Node(1, [])) + m.get(Leaf) + m.get(Pair(null, Some(2))) + m.exists(Pair(1, Some(2))));
		var s:Map<Option<String>, Int> = [Some("x") => 1, None => 2]; Sys.println(s[Some("x")] + s[None]); Sys.println(s.exists(Some("y")));
	}
}
