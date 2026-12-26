interface Named<T> { function name():T; }
class Tag<T> implements Named<T> { final v:T; public function new(v:T) this.v = v; public function name():T return v; public function toString() return "Tag:" + v; }
class Box<T> { public var v:T; public function new(v:T) this.v = v; }
class Text<T> extends Box<T> { public function toString() return "Text(" + v + ")"; }
enum Wrap<T> { One(b:Box<T>); Two(m:Map<String, T>); Three(n:Named<T>); Four(l:Array<Box<T>>); Rec(r:Wrap<T>); F(f:T->T); }
enum Counts { By(m:Map<String, Int>); Ids(m:Map<Int, String>); }
enum Pair<A, B> { P(a:Wrap<A>, b:Box<B>); }
class Main { static function show<T>(v:T):String return Std.string(One(new Text(v)));
	static function main() { Sys.println(One(new Text(2))); Sys.println(Two(["a" => 1])); Sys.println(Three(new Tag("x"))); Sys.println(Four([new Text(1.5), new Text(2.5)])); Sys.println(Rec(One(new Text(true)))); Sys.println(P(One(new Text(1)), new Text("s"))); Sys.println(show([1, 2])); Sys.println("" + Three(new Tag(One(new Text(3))))); Sys.println(By(["n" => 2])); Sys.println(Ids([1 => "one"])); var d:Dynamic = Two(["k" => [1]]); // dynamic-usage-guard: allow the test prints an untyped enum value
		Sys.println(d); } }
