class Two<T> { final a:T; final b:T; var i = 0; public function new(a:T, b:T) { this.a = a; this.b = b; } public function hasNext():Bool return i < 2; public function next():T return i++ == 0 ? a : b; }
class Holder<T> { public var value:Iterator<T>; public function new(value:Iterator<T>) this.value = value; public function read():Iterator<T> return value; public function erase():Dynamic return value; } // dynamic-usage-guard: allow the test passes an iterator through an untyped value
class Base { var i = 0; public function new() {} public function hasNext():Bool return i < 2; public function next():String return "b" + i++; }
class Special extends Base { override public function next():String return "s" + i++; }
/** `array.iterator()` reads the array at each step (haxe_rust-xd1s). **/
class ArraySources {
	static function lazy<T>(a:T, b:T):Iterator<T> return new Two(a, b);
	static function both<T>(a:Array<T>):Iterator<T> return a.iterator();
	static function pairs<T>(a:Array<T>):KeyValueIterator<Int, T> return a.keyValueIterator();
	public static function run() {
		for (v in lazy("x", "y")) Sys.println(v);
		var a = [1, 2]; var it:Iterator<Int> = a.iterator(); var again = it; a[0] = 9; a.push(4);
		while (it.hasNext()) Sys.println(it.next()); Sys.println(again.hasNext()); a.push(5); Sys.println(again.next());
		var g = both(a); a[1] = 20; for (v in g) Sys.println(v);
		var k = pairs(a); a[2] = 30; for (p in k) { Sys.println(p.key + "=" + p.value); if (p.key == 0) a.push(7); }
		var s = 0; for (v in a) { s += v; if (v == 9) a.push(100); } Sys.println(s);
	}
}
/** Records and objects of a parent class as iterators. **/
class Main {
	static inline function checked():Iterator<String> { Sys.println("checked"); return new Special(); }
	static function poly():Iterator<String> { var b:Base = new Special(); return b; }
	static function direct():Iterator<String> return new Special();
	static function main() {
		ArraySources.run();
		var source = {hasNext: () -> true, next: () -> 3};
		var holder = new Holder<Int>(source);
		Sys.println(holder.value.next());
		source.next = () -> 9;
		Sys.println(holder.value.next()); Sys.println(holder.read().next());
		var read:Void->Iterator<Int> = holder.read; Sys.println(read().next()); Sys.println(holder.read() == holder.value);
		var made:Iterator<String> = checked(); Sys.println(made.next());
		for (v in poly()) Sys.println(v); for (v in direct()) Sys.println(v);
		var it = [5, 6].iterator(); var keep:Iterator<Int> = it; var next = keep.next; Sys.println(next() + next()); Sys.println(keep.hasNext());
		var d:Dynamic = holder.erase(); var back:Iterator<Int> = d; Sys.println(back.next()); // dynamic-usage-guard: allow the test passes an iterator through an untyped value
	}
}
