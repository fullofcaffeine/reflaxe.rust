// Inherited methods whose branches give a value of the parent's type parameter (haxe_rust-wjku).
class P<A> {
	public var a:A;
	public function new(a:A) this.a = a;
	public function sw(o:Null<A>):A return switch o { case null: a; case v: v; };
	public function sw2(n:Int, o:A):A { var r = switch n { case 0: a; case _: o; }; return r; }
	public function tr(o:A):A return try o catch (e:Dynamic) a; // dynamic-usage-guard: allow Haxe catch-all in the test
	public function blk(o:A):A { var r = { var t = o; t; }; return r; }
	public function wh(o:A):A { var r = a; var i = 0; while (i++ < 1) r = o; return r; }
}
class PR extends P<{x:Int}> {}
class Main {
	static function main() {
		var pr = new PR({x: 1});
		Sys.println(pr.sw2(0, {x: 2}).x + " " + pr.sw2(1, {x: 2}).x + " " + pr.tr({x: 3}).x + " " + pr.blk({x: 4}).x + " " + pr.wh({x: 5}).x);
		Sys.println(pr.sw(null).x); Sys.println(pr.sw({x: 9}).x);
	}
}
