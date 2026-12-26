import haxe.ds.Option;
enum Kind { Small; Named(s:String); }
class Item { var n:Int; public function new(n) this.n = n; public function toString() return "Item" + n; }
class Main {
	static function find(xs:Array<Int>, f:Int->Bool):Option<Int> { for (x in xs) if (f(x)) return Some(x); return None; }
	static function main() {
		var a:Array<Option<Int>> = [Some(1), None];
		Sys.println(a); Sys.println(Std.string(a)); Sys.println("x" + a); Sys.println(a.join("|"));
		var o:Option<Int> = Some(2); Sys.println(Std.string(o)); Sys.println("found " + find([3, 4], x -> x > 3) + find([], x -> true));
		var s:Option<String> = Some("text"); Sys.println(s); s = None; Sys.println(s);
		var k:Option<Kind> = Some(Named("n")); Sys.println(k); var ks:Array<Option<Kind>> = [k, Some(Small), None]; Sys.println(ks);
		Sys.println(Some(new Item(5))); Sys.println(Some(1.5)); Sys.println(Some([1, 2])); var deep:Array<Array<Option<Bool>>> = [[Some(true)], [None]]; Sys.println(deep);
		var n:Null<Int> = 6; Sys.println(n); Sys.println([n, null]);
		a.push(Some(9)); Sys.println(a.length + " " + a[2]);
	}
}
