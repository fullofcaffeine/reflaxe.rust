enum Holding<T> {
	Has(value:Null<T>);
	Nothing;
}

class Slot<T> {
	public var value:Null<T>;

	public function new(value:Null<T>)
		this.value = value;

	public function get():Null<T>
		return value;
}

class TextSlot extends Slot<String> {
	override function get():Null<String>
		return "<" + value + ">";
}

/** Generic functions and enum cases with a `Null<T>` parameter, used as function values. **/
class Main {
	static function missing<T>(value:Null<T>):Bool
		return value == null;

	static function same<T>(value:Null<T>):Null<T>
		return value;

	static function pick<T>(first:Null<T>, second:T, _:Int):T
		return first == null ? second : first;

	static function apply<A, B>(value:A, f:A->B):B
		return f(value);

	static function main() {
		var numberMissing:Null<Int>->Bool = missing;
		Sys.println(numberMissing(null) + " " + numberMissing(2));
		var textMissing:Null<String>->Bool = missing;
		Sys.println(textMissing("a") + " " + textMissing(null));
		var sameText:Null<String>->Null<String> = same;
		Sys.println(sameText("k") + sameText(null));
		var pickText:(Null<String>, String, Int)->String = pick;
		Sys.println(pickText(null, "b", 1) + pickText("a", "b", 2));
		var holdText:Null<String>->Holding<String> = Has;
		Sys.println(holdText("in") + " " + holdText(null));
		var holdNumber:Null<Int>->Holding<Int> = Has;
		Sys.println(holdNumber(4) + " " + holdNumber(null));
		Sys.println(["x", "y"].map(missing) + " " + ["x", "y"].map(Has));
		Sys.println(apply("w", same) + " " + Lambda.count([1, 2], number -> missing(number)));
		var slot:Slot<String> = new TextSlot("z");
		Sys.println(slot.get() + " " + slot.value);
		var slotMissing:Slot<String>->Bool = missing;
		Sys.println(slotMissing(null) + " " + slotMissing(slot));
	}
}
