// Generic code that nothing calls.
class Box<T> { public final v:T; public function new(v:T) this.v = v; public function list():Array<Array<T>> return [[v]]; public function text():String return "" + [[v]]; }
class Tools {
	public static function show<A>(a:A):String return "" + [[a]];
	public static function raw<A>(a:A):Dynamic return [[a]]; // dynamic-usage-guard: allow untyped values are the subject
	public static function pick<A>(ok:Bool, a:A):A return ok ? a : null;
	public static function same<A>(a:A, b:A):Bool return a == b;
	public static function names<A>(m:Map<String, A>):Array<A> return [for (v in m) v];
}
class Main { static function main() Sys.println("done"); }
