class Cell<T> { public var v:T; public function new(v:T) this.v = v; }
class Plain { public var v:Int; public function new(v:Int) this.v = v; }
class Kid<U> extends Cell<U> { public var items:Array<U>; public function new(v:U) { super(v); items = [v, v]; } }
interface Named { function name():String; }
class Tag<T> implements Named { public var tag:T; public var maybe:Null<T> = null; public function new(t:T) tag = t; public function name() return "tag"; }
class Main {
	static function hide<T>(v:T):Dynamic return new Cell(v); // dynamic-usage-guard: allow the untyped values this test is about
	static function main() {
		var a:Dynamic = {c: new Cell(5)}; Sys.println(a.c.v); // dynamic-usage-guard: allow the untyped values this test is about
		var b:Dynamic = {c: new Plain(6)}; Sys.println(b.c.v); // dynamic-usage-guard: allow the untyped values this test is about
		var c:Dynamic = new Cell(7); Sys.println(c.v); // dynamic-usage-guard: allow the untyped values this test is about
		var d:Dynamic = [new Cell(8)]; Sys.println(d[0].v); // dynamic-usage-guard: allow the untyped values this test is about
		var t = {c: new Cell(9)}; var e:Dynamic = t; Sys.println(e.c.v); // dynamic-usage-guard: allow the untyped values this test is about
		var base:Cell<String> = new Kid("kid"); var f:Dynamic = base; Sys.println(f.v); Sys.println(f.items); Sys.println(f.items[1]); // dynamic-usage-guard: allow the untyped values this test is about
		var named:Named = new Tag(2.5); var g:Dynamic = named; Sys.println(g.tag); Sys.println(g.maybe); g.tag = 3.5; Sys.println(g.tag); // dynamic-usage-guard: allow the untyped values this test is about
		Sys.println(hide([1, 2]).v); Sys.println(hide("h").v); Sys.println(hide(new Cell(4)).v.v);
		Sys.println(Reflect.field(new Cell("r"), "v"));
	}
}
