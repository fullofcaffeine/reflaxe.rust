/**
	Fixture for `DeclarationPathsContract`: a program that declares a `@:const` type parameter.

	`Tag<"tring">` passes a constant type argument, which Haxe 4.3 types as a root-package class named
	`String` (`S` and the string). It sits beside the real `String` in one type.
**/
class DeclarationPathsConstFixture {
	public static var pair:Pair<Tag<"tring">, String>;

	static function main():Void {}
}

class Tag<@:const S> {
	public function new() {}
}

class Pair<A, B> {
	public final first:A;
	public final second:B;

	public function new(first:A, second:B) {
		this.first = first;
		this.second = second;
	}
}
