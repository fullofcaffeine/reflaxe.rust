// Functions whose signature names a type parameter, called through an untyped value (haxe_rust-wbdt).
class Holder<T> {
	var value:T;
	public function new(value:T) this.value = value;
	public function getter():Dynamic return () -> value; // dynamic-usage-guard: allow the test holds untyped functions
	public function mapper():Dynamic return (other:T) -> [value, other]; // dynamic-usage-guard: allow the test holds untyped functions
}
class Main {
	static function keep<T>(v:T):Dynamic return function(x:T):T return x; // dynamic-usage-guard: allow the test holds untyped functions
	static function main() {
		var g = new Holder(4).getter();
		Sys.println(g());
		var s = new Holder("t").mapper();
		Sys.println(s("u"));
		Sys.println(keep(1)(8));
		Sys.println(keep("a")("b"));
	}
}
