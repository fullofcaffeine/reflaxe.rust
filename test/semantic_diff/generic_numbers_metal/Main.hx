class Range<T:Float> { public var low:T; public var high:T; public function new(low:T, high:T) { this.low = low; this.high = high; } public function clamp(v:T):T return v < low ? low : v > high ? high : v; public function size():T return high - low; public function grow(by:T) { high += by; low -= 1; high++; } public function part(at:Float):Float return low + (high - low) * at; public function has(v:T) return v >= low && v <= high && v != high; }
class Steps<T:Int> { var at:T; public function new(at:T) this.at = at; public function next():Int { at++; return at; } public function odd() return at & 1 == 1; public function of(a:Array<String>) return a[at]; }
class Main {
	static function clamp<T:Float>(v:T, low:T, high:T):T return v < low ? low : v > high ? high : v;
	static function sum<T:Float>(items:Array<T>, start:T):T { var total = start; for (item in items) total += item; return total; }
	static function lerp<T:Float>(a:T, b:T, t:Float) return a + (b - a) * t;
	static function abs<T:Float>(v:T):T return v < 0 ? -v : v;
	static function mixed<A:Float, B:Float>(a:A, b:B):Float return a * b + a;
	static function power<T:Int>(v:T):Int { var r = 1; for (i in 0...v) r *= 2; return r; }
	static function root<T:Float>(v:T) return Math.sqrt(v) + Math.max(v, 1) + Math.pow(v, 2);
	static function each<T:Float>(items:Array<T>, f:T->Void) for (i in items) f(i);
	static function most<T:Float>(items:Array<T>):T { var best = items[0]; for (i in 1...items.length) if (items[i] > best) best = items[i]; return best; }
	static function orZero<T:Float>(v:Null<T>):Float return v == null ? 0 : v;
	static function text<T:Float>(v:T, w:T):String return 'v=$v ' + (v + w) + " " + (v % w) + " " + Std.string(v) + " " + Std.int(v);
	static function main() {
		Sys.println(clamp(5, 1, 3)); Sys.println(clamp(0.5, 1.0, 3.0)); Sys.println(sum([1, 2, 3], 10)); Sys.println(sum([1.5, 2], 0.0));
		Sys.println(lerp(1, 3, 0.5)); Sys.println(abs(-4)); Sys.println(abs(-4.5)); Sys.println(mixed(2, 1.5)); Sys.println(power(5)); Sys.println(root(4));
		var seen = 0.0; each([1.5, 2.5], v -> seen += v); Sys.println(seen); Sys.println(most([3, 9, 4])); Sys.println(orZero((null : Null<Int>)) + orZero(2)); Sys.println(text(7, 4)); Sys.println(text(7.5, 2));
		var r = new Range<Int>(1, 9); Sys.println(r.clamp(20)); Sys.println(r.size() + 1); r.grow(2); Sys.println(r.low + " " + r.high); Sys.println(r.part(0.25)); Sys.println(r.has(12)); Sys.println(new Range<Float>(0.5, 1.5).size());
		var s = new Steps<Int>(1); Sys.println(s.next()); Sys.println(s.odd()); Sys.println(s.of(["a", "b", "c"]));
	}
}
