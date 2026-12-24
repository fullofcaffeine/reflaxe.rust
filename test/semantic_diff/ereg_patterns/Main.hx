// Pattern syntax, groups, letters and long texts of EReg against Haxe's interpreter (haxe_rust-x2vd).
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
		for (t in ["aaa", "", "ab", "xaabb", "é1 a"]) for (p in ["a*", "a*?b", "a+?", "(a|ab)(b?)", "(?:a|b)*+b", "(a*)*", "(a*)+b", "(?>a+)b", "a{2}", "a{2,}", "a{,2}", "a{1,2}?b", "^", "$", "\\b", "\\B", "(?=a)", "(?!a).", "(?<!a)b", "(?<=aa|x)b", "([^a])\\1", "(a)?b", "(?:(a)|b)*", "((a)|(b))+", "x|", "[^\\w]", "[a-]+", "[]a]", "[\\]b]", "\\141", "\\x61b?", "(?i)A", "(?i:A)B", "(?s).(?-s).", "\\Qa\\E*", "a(?#c)b", "(?<n>a)\\k<n>", "(?P<n>a)(?P=n)", "\\Aa", "b\\z", "b\\Z", "a\\Kb", "[[:alpha:][:digit:]]+", "[^[:alpha:]]", "\\R", "(a(?=b))b", "(?!(a))b", "(?:a(?:b)?)+$"])
			show(p, "", t);
		for (p in ["a{x}", "{", "}", "]"]) show(p, "", "a{x}]");
		for (t in ["foo\nbar", "bar\n", "\r\nx", "BAR"]) for (o in ["", "m", "s", "i", "gims"]) for (p in ["^bar$", "o.b", "\\R.", "^$", "r$", "[a-c]ar", "(b)ar"]) show(p, o, t);
		for (r in [~/(a)|b/g, ~/b/, ~/(?<=a)b/g, ~/\b/g, ~/$/g, ~/^/gm]) for (t in ["abab", "", "b", "a\nb"]) { Sys.println(r.replace(t, "<$$>")); Sys.println(r.map(t, m -> "[" + m.matched(0) + m.matchedPos().pos + "]")); }
		Sys.println(~/(?<=€)b|é/g.replace("éb€b", "<$$>"));
		Sys.println(~/(a)|b/g.replace("abab", "<$1$$>"));
		var big = new StringBuf(); for (i in 0...20000) big.add("ab ");
		Sys.println(~/(a|b| )*/.match(big.toString()) + " " + ~/(?:ab )+$/.match(big.toString()) + " " + ~/ +/g.split(big.toString()).length + " " + ~/b a/g.replace(big.toString(), "").length);
		Sys.println(try "" + ~/(a+)+$/.match("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaab") catch (e:Dynamic) "stopped"); // dynamic-usage-guard: allow the match throws
	}
}
