// A generic class with optional parameters, used with Option and Either.
import haxe.ds.Option;
import haxe.ds.Either;
class Box<T> {
	public var held:T;
	public function new(held:T) this.held = held;
	public function or(?v:T):T return v == null ? held : v;
	public function put(v:T, ?other:T):Box<T> { held = other == null ? v : other; return this; }
}
class Main {
	static function main() {
		var o = new Box(Some(1));
		Sys.println(o.or()); Sys.println(o.or(None)); Sys.println(o.or(Some(2)));
		Sys.println(o.put(None).held); Sys.println(o.put(None, Some(5)).held);
		var e = new Box<Either<Int, String>>(Left(1));
		Sys.println(e.or()); Sys.println(e.or(Right("r")));
		Sys.println(e.put(Left(3), Right("z")).held);
		var variable:Option<Int> = Some(8);
		Sys.println(o.or(variable)); variable = None; Sys.println(o.or(variable));
	}
}
