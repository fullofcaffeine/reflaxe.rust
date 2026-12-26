interface Box<T> { function all():Array<Null<T>>; }
class SB implements Box<String> { public function new() {} public function all():Array<Null<String>> return ["s", null]; }
class GB<U> implements Box<U> { var v:Null<U>; public function new(v:Null<U>) this.v = v; public function all():Array<Null<U>> return [v, null]; }
class Main {
	static function len(b:Box<String>):String return b.all().join(",");
	static function gen<T>(b:Box<T>):Int { var n = 0; for (x in b.all()) if (x == null) n++; return n; }
	static function main() { Sys.println(len(new SB())); Sys.println(len(new GB("g"))); Sys.println(gen(new SB()) + gen(new GB(1)) + gen(new GB<String>(null))); }
}
