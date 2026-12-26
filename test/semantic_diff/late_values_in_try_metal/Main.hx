interface Shape { function area():Int; }
class Sq implements Shape { final s:Int; public function new(s) this.s = s; public function area() return s * s; }
class Animal { public final n:String; public function new(n) this.n = n; public function talk() return n + "?"; }
class Dog extends Animal { override function talk() return n + "!"; }
enum Tree { Node(l:Tree, r:Tree); Leaf(s:Shape); }
class Main {
	static function check(n:Int) if (n > 1) throw "big " + n;
	static function run<T>(make:Void->T, other:T):T { var out:T; try { out = make(); } catch (e:String) { Sys.println(e); out = other; } return out; }
	static function main() {
		for (n in 1...3) {
			var shape:Shape; try { check(n); shape = new Sq(n); } catch (e:String) { shape = new Sq(9); } Sys.println(shape.area());
			var pet:Animal; try { check(n); pet = new Dog("d"); } catch (e:String) { pet = new Animal("a"); } Sys.println(pet.talk());
			var tree:Tree; try { check(n); tree = Leaf(shape); } catch (e:String) { tree = Node(Leaf(shape), Leaf(shape)); } Sys.println(tree.match(Leaf(_)));
			var f:Int->Int; try { check(n); f = x -> x + n; } catch (e:String) { f = x -> -x; } Sys.println(f(5));
			var r:{a:Int, s:String}; try { check(n); r = {a: n, s: "s"}; } catch (e:String) { r = {a: 0, s: e}; } Sys.println(r.s + r.a);
			var m:Map<String, Int>; try { check(n); m = ["k" => n]; } catch (e:String) { m = new Map(); } Sys.println(m.exists("k"));
		}
		Sys.println(run(() -> 3, 4) + run(() -> { check(7); 1; }, 40));
		Sys.println(run(() -> { check(8); "x"; }, "y") + run(() -> (new Sq(2) : Shape), new Sq(1)).area());
	}
}
