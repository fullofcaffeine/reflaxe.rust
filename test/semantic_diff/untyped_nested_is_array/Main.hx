/** `value is Array` is the only untyped use of an array here: the compiler must still say what the value is. **/
class Main {
	static function main() {
		var rows = [[1.5], [2.5]];
		var untyped_:Dynamic = rows; // dynamic-usage-guard: allow the test asks an untyped value for its type
		Sys.println(Std.isOfType(untyped_, Array) + " " + (untyped_ is Array));
		var text:Dynamic = "text"; // dynamic-usage-guard: allow the test asks an untyped value for its type
		Sys.println(text is Array);
	}
}
