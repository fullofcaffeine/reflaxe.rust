enum Holds<K, V> { M(m:Map<K, V>); Z; }
class Main {
	static function text<K, V>(h:Holds<K, V>):String return Std.string(h);
	static function main() { var hs:Array<Holds<String, Int>> = [M(["a" => 1]), Z]; for (h in hs) { Sys.println(h); Sys.println(text(h)); Sys.println("" + [h]); } } }
