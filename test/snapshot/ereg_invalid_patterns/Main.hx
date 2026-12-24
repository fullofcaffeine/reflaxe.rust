// Wrong patterns throw when the expression is created (haxe_rust-x2vd).
class Main {
	static function show(pattern:String, options:String, text:String):Void {
		var out = pattern + " /" + options + " on '" + text + "':";
		try {
			var r = new EReg(pattern, options);
			if (r.match(text)) {
				var i = 0;
				try while (true) { var g = r.matched(i); out += " " + i + "=" + (g == null ? "none" : "'" + g + "'"); i++; } catch (e:Dynamic) {} // dynamic-usage-guard: allow the end of the groups
				var p = r.matchedPos();
				out += " at " + p.pos + "+" + p.len + " left '" + r.matchedLeft() + "' right '" + r.matchedRight() + "'";
			} else out += " no";
		} catch (e:Dynamic) out += " error"; // dynamic-usage-guard: allow a wrong pattern throws
		Sys.println(out);
	}
	static function main() {
		for (p in ["(", ")", "a**", "^*", "a{2}{3}", "(?=a)*", "*a", "[a", "[b-a]", "a{3,2}", "\\", "(?<=a*)b", "\\2(a)", "(?<n>a)(?<n>b)", "\\k<q>", "\\q", "(?z)", "[[:foo:]]", "a{x}", "{", "}", "]", "a{99999}", "\\1", "(a)\\2", "(?=a\\K)", "(?!(x|(?:a\\K)+))b", "(?<=(?:a{65535}){65535})b", "(?<=a{40000}a{40000})b", "(?x) ^ *"]) show(p, "", "a{x}]");
	}
}
