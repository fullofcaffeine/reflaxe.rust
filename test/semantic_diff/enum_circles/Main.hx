// Enums that contain each other: directly, in a longer circle, through a nullable argument and through `Option`.
import haxe.ds.Option;

enum Odd { One; OddNext(rest:Even); }
enum Even { Zero; EvenNext(rest:Odd); }
enum Json { JNum(n:Float); JArr(items:Array<Json>); JObj(first:Null<Field>); }
enum Field { Pair(name:String, value:Json, next:Null<Field>); }
enum A { ToB(b:B, n:Int); EndA; }
enum B { ToC(c:C); }
enum C { ToA(a:A); EndC(text:String); }
enum Chain { Link(n:Int, rest:Option<Chain>); }
enum Wrap<T> { Hold(value:T, more:Null<Holder<T>>); }
enum Holder<T> { Held(wrap:Wrap<T>); }

class Main {
	static function odd(o:Odd):Int return switch o { case One: 1; case OddNext(EvenNext(r)): 2 + odd(r); case OddNext(Zero): -100; };
	static function json(j:Json):String return switch j {
		case JNum(n): Std.string(n);
		case JArr(items): "[" + items.map(json).join(",") + "]";
		case JObj(null): "{}";
		case JObj(f): "{" + field(f) + "}";
	};
	static function field(f:Field):String return switch f {
		case Pair(name, value, null): '$name:${json(value)}';
		case Pair(name, value, next): '$name:${json(value)},${field(next)}';
	};
	static function count(a:A):String return switch a {
		case ToB(ToC(ToA(next)), n): n + " " + count(next);
		case ToB(ToC(EndC(text)), n): '$n $text';
		case EndA: "end";
	};
	static function sum(c:Chain):Int return switch c { case Link(n, Some(rest)): n + sum(rest); case Link(n, None): n; };

	static function main() {
		var three = OddNext(EvenNext(One));
		Sys.println(odd(three));
		Sys.println(three);
		Sys.println(Type.enumEq(three, OddNext(EvenNext(One))) + " " + Type.enumEq(three, One));
		Sys.println(json(JObj(Pair("a", JArr([JNum(1), JObj(null)]), Pair("b", JNum(2.5), null)))));
		Sys.println(count(ToB(ToC(ToA(ToB(ToC(EndC("done")), 2))), 1)));
		Sys.println(count(ToB(ToC(ToA(EndA)), 7)));
		Sys.println(sum(Link(1, Some(Link(2, Some(Link(3, None)))))));
		var make = [One, OddNext(Zero)].map(EvenNext);
		Sys.println(make);
		var w = Hold("x", Held(Hold("y", null)));
		switch w { case Hold(v, Held(Hold(u, _))): Sys.println(v + u); case _: Sys.println("no"); }
		var untyped_:Array<Any> = [three, w];
		Sys.println(untyped_.length + " " + (untyped_[0] : Odd));
	}
}
