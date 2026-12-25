// CSV parsing, records, grouping, formatting.
using StringTools;
using Lambda;
typedef Row = { name:String, dept:String, salary:Int, ?manager:String }
class Main {
	static final DATA = "name,dept,salary,manager\nAnn,Eng,120,\nBob,Eng,100,Ann\n\"Lee, Jr\",Ops,80,Ann\nZoe,Ops,95,Lee";
	static function split(line:String):Array<String> {
		var out = []; var cur = new StringBuf(); var quoted = false;
		for (i in 0...line.length) switch line.charAt(i) {
			case '"': quoted = !quoted;
			case ',' if (!quoted): out.push(cur.toString()); cur = new StringBuf();
			case c: cur.add(c);
		}
		out.push(cur.toString()); return out;
	}
	static function parse(text:String):Array<Row> {
		var lines = text.split("\n").filter(l -> l.trim() != ""); var head = split(lines.shift());
		return lines.map(l -> { var cells = split(l); var get = (n:String) -> cells[head.indexOf(n)];
			var row:Row = { name: get("name"), dept: get("dept"), salary: Std.parseInt(get("salary")) };
			if (get("manager") != "") row.manager = get("manager"); return row; });
	}
	static function group<T>(rows:Array<T>, key:T->String):Map<String, Array<T>> { var m = new Map(); for (r in rows) { var k = key(r); if (!m.exists(k)) m.set(k, []); m[k].push(r); } return m; }
	static function main() {
		var rows = parse(DATA); var by = group(rows, r -> r.dept); var keys = [for (k in by.keys()) k]; keys.sort((a, b) -> a < b ? -1 : 1);
		for (k in keys) { var list = by[k]; var sum = list.fold((r, n) -> n + r.salary, 0); Sys.println('${k.rpad(".", 6)}${Std.string(sum).lpad(" ", 5)} avg ${Math.round(sum / list.length * 10) / 10}'); }
		rows.sort((a, b) -> b.salary - a.salary);
		for (r in rows) Sys.println(r.name + " <- " + (r.manager ?? "nobody"));
		Sys.println(rows.exists(r -> r.manager == null)); Sys.println(rows.find(r -> r.salary < 90)?.name); Sys.println(rows.count(r -> r.dept == "Eng"));
	}
}
