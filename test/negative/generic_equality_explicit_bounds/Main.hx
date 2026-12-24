// `@:rustGeneric` bounds belong to the author; `==` needs a bound that they leave out.
class Main {
	@:rustGeneric("T: Clone")
	static function same<T>(a:T, b:T):Bool {
		return a == b;
	}

	static function main():Void {
		same(1, 2);
	}
}
