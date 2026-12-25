class Main { static function main() {
	var words:Dynamic = (["alpha", "be"] : Array<Dynamic>); // dynamic-usage-guard: allow the program checks untyped values
	Sys.println(words[0].toUpperCase().length);
	Sys.println(words[0].toUpperCase().charAt(0));
	Sys.println(words[0].length + 1);
	var rows:Dynamic = ([[1, 2], [3]] : Array<Dynamic>); // dynamic-usage-guard: allow the program checks untyped values
	Sys.println(rows[0].concat([7]).length);
	Sys.println("chain " + words[0].toUpperCase().length + " " + rows[0].concat([7]).length);
} }
