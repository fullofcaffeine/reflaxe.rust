/** The object in `inner` already has its type, so it cannot become a `Cell<Int>`. **/
class Cell<T> { public var v:T; public function new(v:T) this.v = v; public static function of<T>(v:T):Cell<T> return new Cell(v); }
class Main {
	static function wrap(n:Null<Int>):Cell<Cell<Int>> { var inner = Cell.of(n); return Cell.of(inner); }
	static function main() Sys.println(wrap(4).v.v + 1);
}
