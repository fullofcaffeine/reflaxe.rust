// Dates, durations, text helpers and formatted logs, all with fixed times.
using StringTools;
using DateTools;
enum abstract Level(Int) { var Debug; var Info; var Error; public function name():String return ["DEBUG", "INFO", "ERROR"][this]; @:op(A >= B) static function ge(a:Level, b:Level):Bool; }
typedef Line = {at:Date, level:Level, text:String};
class Main {
	static function span(ms:Float):String { var p = DateTools.parse(ms); var out = []; if (p.days > 0) out.push(p.days + "d"); if (p.hours > 0) out.push(p.hours + "h"); if (p.minutes > 0) out.push(p.minutes + "m"); out.push(p.seconds + "s"); return out.join(" "); }
	static function table(rows:Array<Array<String>>):String { var widths = [for (c in 0...rows[0].length) { var w = 0; for (r in rows) if (r[c].length > w) w = r[c].length; w; }]; return [for (r in rows) [for (i => c in r) i == 0 ? c.rpad(" ", widths[i]) : c.lpad(" ", widths[i])].join(" | ").rtrim()].join("\n"); }
	static function main() {
		var start = new Date(2024, 1, 28, 22, 30, 15);
		Sys.println(start.toString() + " " + start.getDay() + " " + start.format("%d/%m/%y %H:%M"));
		var later = start.delta(DateTools.hours(26) + DateTools.minutes(5));
		Sys.println(later + " " + span(later.getTime() - start.getTime()));
		Sys.println(DateTools.getMonthDays(new Date(2023, 1, 1, 0, 0, 0)) + " " + new Date(2024, 1, 1, 0, 0, 0).getMonthDays());
		Sys.println(Date.fromString("2020-05-06 07:08:09").getHours() + " " + Date.fromString("2020-05-06").getMonth());
		var lines:Array<Line> = [{at: start, level: Info, text: "started"}, {at: later, level: Error, text: "disk full"}, {at: later, level: Debug, text: "x"}];
		for (l in lines.filter(l -> l.level >= Info)) Sys.println('[${l.at.format("%F %T")}] ${l.level.name().rpad(" ", 5)} ${l.text}');
		Sys.println(table([["name", "n", "%"], ["pen", "12", "5.5"], ["notebook", "3", "10"]]));
		Sys.println("a-b_c d".split("-").join(" ").replace("_", " ").split(" ").map(w -> w.charAt(0).toUpperCase() + w.substr(1)).join(""));
		Sys.println("  x y ".trim() + "|" + "a,b,,c".split(",").length + "|" + "abc".startsWith("ab") + "abc".endsWith("bc") + "abc".contains("z"));
		Sys.println("a b&c=d/é".urlEncode() + " " + "a%20b%26".urlDecode() + " " + "<a href='x'>".htmlEscape(true) + " " + "&lt;b&gt;".htmlUnescape());
		Sys.println("banana".indexOf("an", 2) + " " + "banana".lastIndexOf("an") + " " + "banana".indexOf("x") + " " + "hello".substring(3, 1) + " " + "hello".substr(-3, 2));
		Sys.println(~/a(b)?/g.replace("ab a", "[$1]") + " " + ~/[,;]\s*/g.split("a, b;c").join("|") + " " + EReg.escape("a.b*"));
	}
}
