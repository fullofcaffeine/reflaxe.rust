interface Source<T> { function get(i:Int):Null<T>; }
class Store<T> implements Source<T> { var items:Array<T>; public function new(items:Array<T>) this.items = items; public function get(i:Int):Null<T> return i < items.length ? items[i] : null; }
class Loud<T> extends Store<T> { override public function get(i:Int):Null<T> { Sys.print("! "); return super.get(i); } }
class Nums extends Store<Null<Int>> { public function first():Null<Int> return get(0); }
class Texts extends Store<String> { override public function get(i:Int):Null<String> return super.get(i) == null ? null : super.get(i) + "?"; }
class Shelf<T> {
	var items:Array<T>; var last:Null<T> = null; var byName:Map<String, T> = new Map();
	public function new(items:Array<T>) this.items = items;
	public function at(i:Int):T return items[i];
	public function maybe(i:Int):Null<T> { var found:Null<T> = i < items.length ? items[i] : null; if (found == null) return last; last = found; return found; }
	public function or(i:Int, other:T):T { var v = maybe(i); return v == null ? other : v; }
	public function set(i:Int, v:T):Void { items[i] = v; byName["k" + i] = v; }
	public function named(k:String):Null<T> return byName[k];
	public function take():Null<T> return items.pop();
	public function count(f:T->Bool):Int { var n = 0; for (item in items) if (f(item)) n++; return n; }
	public function each(f:T->Void) for (item in items) f(item);
	public function lastOr(other:T):T return last ?? other;
	public function same(i:Int, v:Null<T>):Bool return items[i] == v;
	public function pair(i:Int):{first:T, second:Null<T>} return {first: items[i], second: items[i + 1]};
}
class Numbers extends Shelf<Null<Int>> {}
class Flags extends Shelf<Null<Bool>> { public function flip(i:Int) { var v = at(i); set(i, v == null ? null : !v); } }
class Words extends Shelf<Null<String>> {}
/** Generic classes whose type argument is itself nullable, also through a child class, an interface and a function value. **/
class Main {
	static function twice<T>(s:Source<T>):Array<Null<T>> return [s.get(0), s.get(1)];
	static function sources() {
		var a:Source<Null<Int>> = new Store<Null<Int>>([null, 2]); var x = a.get(0); var y:Null<Int> = a.get(1); Sys.println(x + " " + y);
		var b:Store<Null<Int>> = new Loud<Null<Int>>([4]); Sys.println(b.get(0) + " " + b.get(5));
		var n = new Nums([null, 3]); Sys.println(n.first() + " " + n.get(1)); var f = n.get; Sys.println(f(1) + " " + f(0));
		var t:Store<String> = new Texts(["q"]); Sys.println(t.get(0) + " " + t.get(1)); var g = t.get; Sys.println(g(0) + " " + g(3));
		var s:Source<String> = t; Sys.println(s.get(0)); Sys.println(twice(s).length);
		var h = a.get; Sys.println(h(1));
	}

	static function shelves() {
		var n = new Numbers([1, null, 3]);
		Sys.println(n.at(0) + " " + n.at(1) + " " + n.maybe(1) + " " + n.maybe(2) + " " + n.maybe(1) + " " + n.or(9, 8));
		n.set(1, 7); n.set(0, null); Sys.println(n.named("k1") + " " + n.named("k0") + " " + n.named("zz") + " " + n.at(0));
		Sys.println(n.count(v -> v == null) + " " + n.count(v -> v != null && v > 2)); n.each(v -> Sys.print(v + ";")); Sys.println("");
		Sys.println(n.take() + " " + n.lastOr(4) + " " + n.same(0, null) + " " + n.same(1, 7) + " " + n.pair(0).first + " " + n.pair(0).second);
		var f = new Flags([true, null]); f.flip(0); f.flip(1); Sys.println(f.at(0) + " " + f.at(1) + " " + f.or(5, true));
		var w = new Words(["a", null]); Sys.println(w.at(1) + " " + w.maybe(1) + " " + w.or(0, "z") + " " + w.take() + " " + w.take() + " " + w.take());
	}

	static function main() {
		sources();
		shelves();
	}
}
