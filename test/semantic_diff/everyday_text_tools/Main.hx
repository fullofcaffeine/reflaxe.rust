import haxe.ds.StringMap;
// Text tools: edit distance, a trie, run lengths, a simple diff, roman numbers, wrapping and a state machine.
class Trie { final next = new StringMap<Trie>(); var word = false; public function new() {}
	public function add(s:String) { var t = this; for (i in 0...s.length) { var c = s.charAt(i); if (!t.next.exists(c)) t.next.set(c, new Trie()); t = t.next.get(c); } t.word = true; }
	public function find(prefix:String):Array<String> { var t = this; for (c in prefix.split("")) { t = t.next.get(c); if (t == null) return []; } var out = []; t.collect(prefix, out); out.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0); return out; }
	function collect(s:String, out:Array<String>) { if (word) out.push(s); for (c => t in next) t.collect(s + c, out); } }
enum Change { Keep(s:String); Add(s:String); Drop(s:String); }
class Main {
	static function distance(a:String, b:String):Int { var row = [for (j in 0...b.length + 1) j]; for (i in 1...a.length + 1) { var last = row[0]; row[0] = i; for (j in 1...b.length + 1) { var held = row[j]; row[j] = Std.int(Math.min(Math.min(row[j] + 1, row[j - 1] + 1), last + (a.charAt(i - 1) == b.charAt(j - 1) ? 0 : 1))); last = held; } } return row[b.length]; }
	static function runs(s:String):String { var out = new StringBuf(), i = 0; while (i < s.length) { var j = i; while (j < s.length && s.charCodeAt(j) == s.charCodeAt(i)) j++; out.add(j - i); out.addChar(s.charCodeAt(i)); i = j; } return out.toString(); }
	static function unruns(s:String):String { var r = ~/([0-9]+)(.)/; var out = ""; while (r.match(s)) { out += [for (_ in 0...Std.parseInt(r.matched(1))) r.matched(2)].join(""); s = r.matchedRight(); } return out; }
	static function diff<T>(a:Array<T>, b:Array<T>, show:T->String):Array<Change> {
		var t = [for (_ in 0...a.length + 1) [for (_ in 0...b.length + 1) 0]]; var i = a.length, j = b.length;
		while (--i >= 0) { j = b.length; while (--j >= 0) t[i][j] = a[i] == b[j] ? t[i + 1][j + 1] + 1 : t[i + 1][j] > t[i][j + 1] ? t[i + 1][j] : t[i][j + 1]; }
		var out = []; i = j = 0;
		while (i < a.length || j < b.length) if (i < a.length && j < b.length && a[i] == b[j]) { out.push(Keep(show(a[i]))); i++; j++; } else if (j < b.length && (i == a.length || t[i][j + 1] > t[i + 1][j])) out.push(Add(show(b[j++]))) else out.push(Drop(show(a[i++])));
		return out;
	}
	static function roman(n:Int):String { var out = ""; for (p in [{v: 10, s: "X"}, {v: 9, s: "IX"}, {v: 5, s: "V"}, {v: 4, s: "IV"}, {v: 1, s: "I"}]) while (n >= p.v) { out += p.s; n -= p.v; } return out; }
	static function comments(s:String):String { var state = 0, out = ""; for (c in StringTools.iterator(s)) { var ch = String.fromCharCode(c); switch [state, ch] { case [0, "/"]: state = 1; case [0, '"']: state = 4; out += ch; case [1, "*"]: state = 2; case [1, _]: state = 0; out += "/" + ch; case [2, "*"]: state = 3; case [3, "/"]: state = 0; case [3, "*"]: case [3, _]: state = 2; case [4, '"']: state = 0; out += ch; case [2, _]: case _: out += ch; } } return out; }
	static function main() {
		Sys.println([for (p in [["kitten", "sitting"], ["", "abc"], ["same", "same"]]) distance(p[0], p[1])]);
		var t = new Trie(); for (w in ["car", "card", "care", "cat", "dog"]) t.add(w); Sys.println(t.find("car") + " " + t.find("ca").length + " " + t.find("x"));
		var r = runs("aaabccdddd"); Sys.println(r + " " + unruns(r));
		Sys.println([for (c in diff("a b c d".split(" "), "b c x d".split(" "), s -> s)) switch c { case Keep(s): " " + s; case Add(s): "+" + s; case Drop(s): "-" + s; }].join(""));
		Sys.println([for (c in diff([1, 2, 3], [1, 3, 4], n -> "" + n)) Std.string(c)].join(" "));
		Sys.println([for (i in [1, 4, 9, 14, 38]) roman(i)].join(" ")); Sys.println(comments('a /* x ** */ b / c "/* no */" d'));
	}
}
