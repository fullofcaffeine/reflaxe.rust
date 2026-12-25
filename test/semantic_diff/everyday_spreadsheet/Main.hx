// A spreadsheet: cells with formulas, dependency order, cycles, and undo by snapshots.
enum Cell { Empty; Text(s:String); Number(v:Float); Formula(source:String, parts:Array<Part>); }
enum Part { Lit(v:Float); Ref(at:Pos); Sum(from:Pos, to:Pos); Op(c:String); }
enum Outcome { Value(v:Float); Failure(why:String); }
@:structInit class PosData { public final col:Int; public final row:Int; }
abstract Pos(PosData) from PosData {
	public var col(get, never):Int; public var row(get, never):Int; inline function get_col() return this.col; inline function get_row() return this.row;
	@:from static function parse(s:String):Pos { var d:PosData = {col: s.charCodeAt(0) - "A".code, row: Std.parseInt(s.substr(1)) - 1}; return d; }
	@:to public function toString():String return String.fromCharCode("A".code + this.col) + (this.row + 1);
	@:op(A == B) static function same(a:Pos, b:Pos):Bool return a.col == b.col && a.row == b.row;
}
class Sheet {
	var cells:Map<String, Cell> = []; final history:Array<Map<String, Cell>> = [];
	public function new() {}
	public function set(at:Pos, text:String):Sheet { history.push(cells.copy()); cells[at] = read(text); return this; }
	public function undo():Bool { var old = history.pop(); if (old == null) return false; cells = old; return true; }
	static function read(s:String):Cell {
		if (s == "") return Empty;
		var n = Std.parseFloat(s); if (!Math.isNaN(n)) return Number(n);
		if (s.charAt(0) != "=") return Text(s);
		var parts = [], e = ~/^\s*(SUM\(([A-Z][0-9]+):([A-Z][0-9]+)\)|[A-Z][0-9]+|[0-9.]+|[-+*\/])/, rest = s.substr(1);
		while (rest.length > 0 && e.match(rest)) { var t = e.matched(1); parts.push(if (e.matched(2) != null && e.matched(2) != "") Sum(e.matched(2), e.matched(3)) else if (~/^[A-Z]/.match(t)) Ref(t) else if (~/^[0-9]/.match(t)) Lit(Std.parseFloat(t)) else Op(t)); rest = e.matchedRight(); }
		return Formula(s, parts);
	}
	public function get(at:Pos, ?busy:Array<Pos>):Outcome {
		if (busy == null) busy = [];
		for (b in busy) if (b == at) return Failure("cycle " + busy.map(p -> p.toString()).join(">"));
		return switch cells[at] {
			case null | Empty: Value(0); case Text(_): Failure('text in $at'); case Number(v): Value(v);
			case Formula(_, parts): calc(parts, busy.concat([at]));
		};
	}
	function calc(parts:Array<Part>, busy:Array<Pos>):Outcome {
		var total = 0.0, op = "+";
		for (p in parts) {
			var v = switch p {
				case Op(c): op = c; continue;
				case Lit(v): v;
				case Ref(at): switch get(at, busy) { case Value(v): v; case f = Failure(_): return f; };
				case Sum(a, b): var s = 0.0; for (r in a.row...b.row + 1) for (c in a.col...b.col + 1) switch get(({col: c, row: r} : PosData), busy) { case Value(v): s += v; case Failure(why) if (why.indexOf("text") == 0): case f: return f; } s;
			}
			total = switch op { case "+": total + v; case "-": total - v; case "*": total * v; case "/" if (v == 0): return Failure("division by zero"); case _: total / v; };
		}
		return Value(total);
	}
	public function show(names:Array<Pos>):String return [for (n in names) n + "=" + switch get(n) { case Value(v): "" + v; case Failure(w): "#" + w; }].join(" ");
}
class Main {
	static function main() {
		var s = new Sheet().set("A1", "10").set("A2", "2.5").set("A3", "note").set("B1", "=A1*A2-5").set("B2", "=SUM(A1:A3)").set("C1", "=B1/B2");
		var all:Array<Pos> = ["A1", "A3", "B1", "B2", "C1", "D9"];
		Sys.println(s.show(all)); s.set("A2", "=C1"); Sys.println(s.show(all)); s.undo(); s.set("A1", "0").set("A2", ""); Sys.println(s.show(all)); while (s.undo()) {} Sys.println(s.show(all));
	}
}
