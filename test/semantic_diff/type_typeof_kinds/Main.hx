enum Color { Red; Rgb(r:Int); }
class Animal { public function new() {} public function speak() return "..."; }
class Dog extends Animal {}
/** `Type.typeof` for every kind of value (haxe_rust-t0h9). **/
class Main {
	static function kind(v:Dynamic):String // dynamic-usage-guard: allow Type.typeof takes an untyped value
		return switch (Type.typeof(v)) {
			case TNull: "null";
			case TInt: "int";
			case TFloat: "float";
			case TBool: "bool";
			case TFunction: "function";
			case TObject: "object";
			case TClass(c): "class " + Type.getClassName(c);
			case TEnum(e): "enum " + Type.getEnumName(e);
			case TUnknown: "unknown";
		};
	static function twice(n:Int):Int return n * 2;
	static function main() {
		var animal:Animal = new Dog();
		var text:Null<String> = null;
		var untyped_function:Dynamic = twice; // dynamic-usage-guard: allow Type.typeof takes an untyped value
		for (name in [kind(null), kind(1), kind(1.5), kind(true), kind("s"), kind(text), kind([1, 2]), kind(["a"]), kind([animal]),
			kind({a: 1}), kind(Red), kind(Rgb(1)), kind(new Animal()), kind(animal), kind(twice), kind(() -> 1), kind(untyped_function),
			kind(animal.speak), kind(["k" => 1]), kind(haxe.Json.parse("[1]")), kind(haxe.Json.parse('{"a":1}')), kind(Dog), kind(Color),
			kind(haxe.io.Bytes.alloc(1))])
			Sys.println(name);
		Sys.println(Type.typeof(twice).match(TFunction));
		Sys.println(Type.enumEq(Type.typeof(animal), TClass(Dog)));
	}
}
