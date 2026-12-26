enum Res<T> { Ok(v:T); Err(m:String); }
class Cell<T> { public var v:T; public function new(v:T) this.v = v; public static function of<T>(v:T):Cell<T> return new Cell(v); public static function ok<T>(v:T):Res<T> return Ok(v); }
class Main {
	static function nestC(n:Null<Int>):Cell<Res<Int>> return new Cell(Cell.ok(n));
	static function nestD(n:Null<Int>):Cell<Cell<Int>> return new Cell(Cell.of(n));
	static function nestO(n:Null<Int>):Cell<Cell<Int>> return Cell.of(Cell.of(n));
	static function main() { Sys.println(switch nestC(4).v { case Ok(v): v + 1; case Err(_): 0; }); Sys.println(nestD(4).v.v + 1); Sys.println(nestO(4).v.v + 1); }
}
