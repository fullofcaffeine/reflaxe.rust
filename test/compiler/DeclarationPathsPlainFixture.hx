/**
	Fixture for `DeclarationPathsContract`: a program with no type parameter that accepts a constant
	type argument, so the root-package class `String` can be remembered by its printed path.
**/
class DeclarationPathsPlainFixture {
	public static var pair:PlainPair<Int, String>;

	static function main():Void {}
}

class PlainPair<A, B> {
	public final first:A;
	public final second:B;

	public function new(first:A, second:B) {
		this.first = first;
		this.second = second;
	}
}
