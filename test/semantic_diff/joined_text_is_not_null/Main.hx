class Main {
	static function first<T>(it:Array<T>, ?or:T):Null<T> { for (x in it) return x; return or; }
	static function main() {
		Sys.println(first([5]) + "a");
		Sys.println(first([]) + "b");
		Sys.println("c" + first([]));
		var s:Null<String> = first([]);
		Sys.println(s + "d");
		var t = first([]) + "e" + first([]); t += "f"; Sys.println(t); Sys.println(t.length);
		var u:Null<String> = null; u = u + "g"; Sys.println(u); Sys.println(first(["x"]) + "h" == "xh");
	}
}
