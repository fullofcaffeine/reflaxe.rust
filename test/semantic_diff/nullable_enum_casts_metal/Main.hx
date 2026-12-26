interface Shape { function area():Int; }
class Sq implements Shape { public function new() {} public function area() return 4; }
enum Tree { Leaf(s:Shape); Two(a:Tree, b:Tree); }
class Main {
	static function n(t:Tree):Int return switch t { case Leaf(s): s.area(); case Two(a, b): n(a) + n(b); }
	static function main() { var a:Null<Tree> = Two(Leaf(new Sq()), Leaf(new Sq())); Sys.println((cast a : Tree).match(Leaf(_))); Sys.println(switch (cast a : Tree) { case Leaf(_): 1; case Two(x, _): n(x); }); Sys.println(n(cast a)); for (i in 0...2) { var b:Null<Tree> = a; Sys.println(n(cast b) + n(cast b) + n(cast a)); } var t:Null<String> = "abc"; Sys.println((cast t : String).length + (cast t : String) + (cast t : String).charAt(1)); var f = () -> n(cast a); Sys.println(f() + f()); }
}
