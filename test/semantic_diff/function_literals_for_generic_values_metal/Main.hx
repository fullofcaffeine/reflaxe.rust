class Base<T> {
	public final value:T;
	public function new(value:T) this.value = value;
	public function map<U>(f:T->U):Base<U> return new Base(f(value));
	public function both<U>(other:U, join:(T, U) -> Dynamic):Dynamic return join(value, other); // dynamic-usage-guard: allow test of an untyped result
}
class Lazy extends Base<Void->Dynamic> { // dynamic-usage-guard: allow test of an untyped function result
	public function new(n:Int) super(() -> n * 2);
}
class Money extends Base<Void->Float> {
	public function new() super(() -> 3);
	public function other(b:Base<Void->Float>):Float return b.value() / 2;
}
class Main {
	static function main() {
		Sys.println(new Lazy(4).value());
		Sys.println(new Money().value() / 2);
		Sys.println(new Money().other(new Base<Void->Float>(() -> 5)));
		Sys.println(new Base(3).map(x -> x + 1).map(x -> "v" + x).value);
		Sys.println(new Base(3).both("a", (n, t) -> t + n));
		Sys.println(new Base(3).both(4, (n, t) -> t + n));
		var makers:Base<Array<Void->Dynamic>> = new Base<Array<Void->Dynamic>>([() -> 1, () -> "two"]); // dynamic-usage-guard: allow test of untyped function results
		makers.value.push(() -> 3.5);
		makers.value.unshift(() -> "zero");
		Sys.println([for (m in makers.value) Std.string(m())].join(" "));
	}
}
