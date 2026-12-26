enum Msg<T> { Done(id:Int, v:T); Failed(why:String); }
enum Only { Box(o:Thing); }
class Thing { public final n:Int; public function new(n) this.n = n; }
class Main {
	static function risky(n:Int):Int { if (n > 1) throw "big"; return n; }
	static function wrap<T>(make:Void->T):Msg<T> { var out = try Done(1, make()) catch (e:String) Failed(e); return out; }
	static function main() {
		for (n in 0...3) { var m = try Done(n, risky(n)) catch (e:String) Failed(e); Sys.println(m); }
		var o = try Box(new Thing(risky(1))) catch (e:String) Box(new Thing(-1)); switch o { case Box(t): Sys.println(t.n); }
		Sys.println(wrap(() -> "a") + " " + wrap(() -> risky(5)));
		var late:Only; var set = () -> late = Box(new Thing(7)); set(); switch late { case Box(t): Sys.println(t.n); }
		var count:Int; var name:String; var things:Array<Int>; var thing:Thing;
		var fill = () -> { var own:Int; own = 4; count = own; name = "n" + own; things = [own]; thing = new Thing(own); };
		fill(); Sys.println(count + name + things + thing.n);
		var down:Int->Int; down = n -> n == 0 ? 0 : 1 + down(n - 1); Sys.println(down(4));
		var even:Int->Bool, odd:Int->Bool = null; even = n -> n == 0 || odd(n - 1); odd = n -> n != 0 && even(n - 1); Sys.println(even(6) + " " + odd(6));
		var chosen:String; if (count > 3) chosen = "many" else chosen = "few"; var tell = () -> chosen; Sys.println(tell());
		var pair = try {a: risky(1), b: Box(new Thing(2))} catch (e:String) null; Sys.println(pair.a);
	}
}
