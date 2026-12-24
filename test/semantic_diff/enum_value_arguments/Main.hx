// Names, positions and arguments of enum values in harder places (haxe_rust-6mc8).
import haxe.ds.Option;
class Node { public function new() {} public function toString() return "node"; }
enum Tree { Leaf(n:Node); Pair(a:Tree, b:Null<Tree>); Many(l:Array<Int>, f:Null<Float>); }
class Main {
	static function name<T:EnumValue>(v:T):String return Type.enumConstructor(v);
	static function main() {
		var t = Pair(Leaf(new Node()), null);
		Sys.println(name(t) + name(Leaf(null))); Sys.println(t.getParameters()); Sys.println(Many([1], null).getParameters());
		var maybe:Null<Tree> = t; if (maybe != null) Sys.println(maybe.getName());
		var o:Option<Int> = Some(3); Sys.println(o.getName() + o.getIndex());
		var any:Dynamic = t; Sys.println(Type.enumIndex(any)); // dynamic-usage-guard: allow the test asks an untyped enum value
	}
}
