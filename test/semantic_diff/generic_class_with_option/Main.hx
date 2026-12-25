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
		trace(o.or()); trace(o.or(None)); trace(o.or(Some(2)));
		trace(o.put(None).held); trace(o.put(None, Some(5)).held);
		var e = new Box<Either<Int, String>>(Left(1));
		trace(e.or()); trace(e.or(Right("r")));
		trace(e.put(Left(3), Right("z")).held);
		var variable:Option<Int> = Some(8);
		trace(o.or(variable)); variable = None; trace(o.or(variable));
	}
}
