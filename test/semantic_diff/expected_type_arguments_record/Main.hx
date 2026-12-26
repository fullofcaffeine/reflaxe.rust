class Cell<T> { public var v:T; public function new(v:T) this.v = v; public static function of<T>(v:T):Cell<T> return new Cell(v); }
class Main {
	static function main() {
		var n:Null<Int> = 41;
		var rec:{c:Cell<Int>} = {c: Cell.of(n)}; Sys.println(rec.c.v + 1);
	}
}
