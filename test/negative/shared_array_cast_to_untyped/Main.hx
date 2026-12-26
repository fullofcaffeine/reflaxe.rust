/** A cast cannot give untyped elements to an array that other code can still use. **/
class Main {
	static function main() {
		var numbers = [1, 2];
		var untypedNumbers:Array<Dynamic> = cast numbers; // dynamic-usage-guard: allow the untyped array this test is about
		untypedNumbers.push("three");
		Sys.println(numbers);
	}
}
