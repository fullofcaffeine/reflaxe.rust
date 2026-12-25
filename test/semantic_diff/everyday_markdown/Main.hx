// Regular expressions, templates of text, date parts, string tools.
using StringTools;
typedef Link = { url:String, text:String, ?title:String }
class Markdown {
	static final LINK = ~/\[([^\]]+)\]\(([^ )]+)(?: "([^"]*)")?\)/g; static final BOLD = ~/\*\*(.+?)\*\*/g;
	public static function links(s:String):Array<Link> { var out:Array<Link> = []; var rest = s; var r = ~/\[([^\]]+)\]\(([^ )]+)(?: "([^"]*)")?\)/; while (r.match(rest)) { var l:Link = {text: r.matched(1), url: r.matched(2)}; if (r.matched(3) != null) l.title = r.matched(3); out.push(l); rest = r.matchedRight(); } return out; }
	public static function html(s:String) return [for (p in s.split("\n\n")) line(p.trim())].join("\n");
	static function line(p:String):String { var level = 0; while (p.charAt(level) == "#") level++; var body = BOLD.replace(p.substr(level).trim().htmlEscape(), "<b>$1</b>"); body = LINK.map(body, r -> '<a href="${r.matched(2)}">${r.matched(1).toUpperCase()}</a>'); return level > 0 ? '<h$level>$body</h$level>' : '<p>$body</p>'; }
}
class Main { static function main() { var t = "# Hello **you**\n\nSee [docs](http://x.y/a) & [more](z \"Zed\") now.\n\n## End"; Sys.println(Markdown.html(t)); for (l in Markdown.links(t)) Sys.println(l.text + "|" + l.url + "|" + l.title); var w = ~/[\s,;]+/g.split("a, b;c   d"); Sys.println(w.length + ":" + w.join("/")); var p = ~/(\d+)-(\d+)/; if (p.match("x 10-25 y")) { var pos = p.matchedPos(); Sys.println(p.matchedLeft() + "<" + pos.pos + "," + pos.len + ">" + p.matchedRight() + (Std.parseInt(p.matched(2)) - Std.parseInt(p.matched(1)))); } Sys.println("camelCaseWord".split("").map(c -> c == c.toUpperCase() ? "_" + c.toLowerCase() : c).join("")); Sys.println("a%20b+c".urlDecode() + " " + "é &".urlEncode()); Sys.println("x".rpad("ab", 6) + "|" + "  t ".ltrim() + "|" + "abc".startsWith("ab") + "abc".endsWith("bc") + "abc".contains("d")); Sys.println("t".code + " " + "tel".charCodeAt(9)); } }
