/** One object cannot give the same field in two Rust forms. **/
class Animal {
	public function new() {}
}

class Dog extends Animal {}

class Pen {
	public function new() {}

	public function pick():Dog
		return new Dog();
}

class Main {
	static function any<T:{function pick():Animal;}>(pen:T):Bool
		return pen.pick() != null;

	static function dog<T:{function pick():Dog;}>(pen:T):Bool
		return pen.pick() != null;

	static function main() {
		var pen = new Pen();
		Sys.println(any(pen));
		Sys.println(dog(pen));
	}
}
