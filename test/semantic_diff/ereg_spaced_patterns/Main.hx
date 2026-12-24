// White space between an item, its quantifier and a suffix with (?x), and letters that share a case (haxe_rust-x2vd).
class Main {
	static function show(p:String, o:String, t:String) {
		var r = new EReg(p, o);
		Sys.println(p + " " + t + " " + (r.match(t) ? r.matched(0) + r.matchedPos().pos : "no"));
	}
	static function main() {
		for (p in ["(?<=a{65535})b", "(?x) a + b # c\n d [ ]", "(?x) a {2}", "(?x) a + + b", "(?x) a + ? b", "(?x) a # c\n * b", "a +b", "(?x) (?-x: a) * b"]) for (t in ["xab", "aabd ", "aab", "a a a+b"]) show(p, "", t);
		for (t in ["ı", "i", "I", "İ", "ſ", "K"]) for (p in ["i", "ı", "s", "k"]) show(p, "i", t);
	}
}
