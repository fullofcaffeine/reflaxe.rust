// Switches over enum abstracts and loops that always return, array handles in generic code, reused untyped values.
enum abstract Level(Int) { var Low = 1; var High = 2; }
enum abstract Tone(String) to String { var Soft = "soft"; var Loud = "loud"; }
enum abstract Part(Float) { var Half = 0.5; var One = 1.0; }
class Main {
	static function level(l:Level):String {
		switch (l) { case Low: return "low"; case High: return "high"; }
	}
	static function maybe(l:Null<Level>):String { switch (l) { case Low: return "low"; case High: return "high"; case null: return "null"; } }
	static function part(p:Part):String { switch (p) { case Half: return "half"; case One: return "one"; } }
	static function tried(l:Level):String { try { switch (l) { case Low: return "low"; case High: throw "thrown"; } } catch (e:String) { return e; } }
	static function tone(t:Tone):Int {
		switch (t) { case Soft: return 1; case Loud: if (t == Loud) return 2 else throw "no"; }
	}
	static function partly(l:Level):String { switch (l) { case Low: return "low"; case High: } return "rest"; }
	static function double(limit:Int):Int { var i = 1; do { if (i >= limit) return i; i *= 2; } while (true); }
	static function same<T>(values:Array<T>):Array<T> { var copy = values; copy = values; return values == copy ? copy : values; }
	static function wrap(d:Dynamic):Dynamic { var o:Dynamic = {n: d, m: d}; return o.n + o.m + d; } // dynamic-usage-guard: allow the test stores one untyped value in two fields
	static function main() {
		Sys.println(level(Low) + level(High)); Sys.println(tone(Soft) + tone(Loud)); Sys.println(partly(Low) + partly(High));
		Sys.println(double(20)); Sys.println(same([1, 2]).length); Sys.println(wrap(2)); Sys.println(wrap("a"));
		Sys.println(maybe(null) + maybe(High) + part(Half) + part(One) + tried(Low) + tried(High));
		// A value that the enum abstract does not declare passes every case, and the function gives null.
		Sys.println(level(cast 7)); Sys.println(maybe(cast 7)); Sys.println(part(cast 2.5)); Sys.println(tried(cast 7));
	}
}
