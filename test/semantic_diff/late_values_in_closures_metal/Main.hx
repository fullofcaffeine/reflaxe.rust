interface Src<T> { function next():T; }
class Fixed<T> implements Src<T> { final v:T; public function new(v) this.v = v; public function next():T { return v; } }
class Fails<T> implements Src<T> { var left:Int; final v:T; public function new(n, v) { left = n; this.v = v; } public function next():T { if (left-- > 0) throw "left " + left; return v; } }
class Box<T> {
	var src:Src<T>; public var tries = 0;
	public function new(src) this.src = src;
	public function get(fallback:Src<T>):T { for (_ in 0...6) { var out:T; try { out = src.next(); } catch (e:String) { tries++; continue; } return out; } return fallback.next(); }
	public function pair():Array<T> { var a:T, b:T; try { a = src.next(); b = a; } catch (e:String) { return []; } return [a, b, a]; }
}
class Main {
	static function choose<T>(first:Bool, a:T, b:T):T { var got:T; var pick = () -> got = first ? a : b; pick(); return got; }
	static function both<T>(a:T, twice:T->T):T { var x:T; try { x = twice(a); x = twice(x); } catch (e:String) { x = a; } var again = () -> x; return again(); }
	static function main() {
		var b = new Box(new Fails(2, "ok")); Sys.println(b.get(new Fixed("no")) + b.tries);
		var c = new Box(new Fails(9, 1)); Sys.println(c.get(new Fixed(7)) + c.tries);
		Sys.println(new Box(new Fixed("p")).pair().join("") + new Box(new Fails(1, "p")).pair().length);
		Sys.println(choose(true, 1, 2) + choose(false, 1, 2)); Sys.println(choose(false, "a", "b"));
		Sys.println(both(3, n -> n * 2)); Sys.println(both("x", s -> s.length > 1 ? throw "long" : s + s));
		var src:Src<Int>; try { src = new Fails(0, 5); } catch (e:String) { src = new Fixed(1); } var read = () -> src.next(); Sys.println(read() + src.next());
		var f:Void->Src<Int>; try { f = () -> src; } catch (e:String) { f = null; } Sys.println(f().next());
	}
}
