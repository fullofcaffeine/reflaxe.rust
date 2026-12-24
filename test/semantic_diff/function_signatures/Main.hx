// A function used where Haxe expects another signature (haxe_rust-p906.8).
class Base { public function new() {} public function name() return "base"; }
class Sub extends Base { override public function name() return "sub"; }
typedef Handler = {f:Int->Void};
class Main {
	static function make():(?Int) -> Int return function(?v:Int):Int { Sys.println(v); return 1; };
	static function invoke(cb:(?Int) -> Void) cb(4);
	static function run(cb:Void->Void) if (cb == null) Sys.println("none") else cb();
	static function count():Int { Sys.println("count"); return 1; }
	static function text(b:Base):String return b.name();
	static function use(f:Sub->Base->Void) f(new Sub(), new Base());
	static function floats(f:Float->Float):Float return f(1.5);
	static function build(f:Void->Base) Sys.println(f().name());
	static function ints(f:Int->Float) Sys.println(f(3) / 2);
	var stored:Void->Void;
	function new(f:Void->Void) stored = f;
	static function main() {
		invoke(make());
		run(count); var c = count; run(c); run(c); run(null); var none:Void->Int = null; run(none);
		use(function(a:Base, b:Base) { return text(a) + text(b); });
		var join = function(a:Base, b:Base):String { Sys.println(text(a) + text(b)); return ""; }; use(join);
		build(function():Sub return new Sub()); var mk = function():Sub return new Sub(); build(mk); build(() -> new Sub());
		var half = function(x:Float):Float return x / 2; ints(half);
		var whole = function(x:Float):Int return Std.int(x); Sys.println(floats(whole) / 2);
		var m = new Main(c); m.stored(); m.stored = c; m.stored();
		var list:Array<Void->Void> = [c, count]; list.push(c); for (f in list) f();
		var v:Void->Void = c; v(); v = count; v();
		var h:Handler = {f: function(i) return i + 1}; h.f(2);
		var log:Int->Int = function(i) { Sys.println("i" + i); return i; }; for (i in 0...2) [1, 2].map(log); var each:Int->Void = log; each(7);
		var ret = pick(true); ret();
	}
	static function pick(b:Bool):Void->Void { var c = count; return b ? c : null; }
}
