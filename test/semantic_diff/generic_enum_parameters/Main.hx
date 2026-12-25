import haxe.ds.Either;
import haxe.ds.Option;

// Type.enumParameters, enumIndex and enumConstructor of generic enums.
enum Tree<T> { Leaf(v:T); Node(l:Tree<T>, r:Tree<T>); }
enum Opt<T> { Has(v:Null<T>, n:Int); Nothing; }
class Main {
	static function describe<T>(o:Option<T>):String return Type.enumConstructor(o) + Type.enumIndex(o) + Type.enumParameters(o);
	static function first<T>(t:Tree<T>):String return "" + Type.enumParameters(t)[0];
	static function main() {
		Sys.println(Type.enumParameters(Some("v")));
		Sys.println(Type.enumParameters(Some(3)).length);
		var e:Either<Int, String> = Left(1);
		Sys.println(Type.enumParameters(e) + Type.enumConstructor(e));
		Sys.println(describe(Some(1)) + describe(Some("a")) + describe(Some([1, 2])));
		var none:Option<Int> = None;
		Sys.println(describe(none));
		Sys.println(first(Leaf(4)) + first(Node(Leaf("x"), Leaf("y"))));
		Sys.println(Type.enumParameters(Has("s", 2)) + "" + Type.enumParameters((Has(null, 1) : Opt<String>)));
	}
}
