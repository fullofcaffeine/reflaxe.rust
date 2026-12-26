class Main {
	static function get<U>(m:Map<String, Null<U>>, k:String):Null<U> return m.get(k);
	static function fill<U>(ks:Array<String>, v:Null<U>):Map<String, Null<U>> { var m:Map<String, Null<U>> = new Map(); for (k in ks) m[k] = v; return m; }
	static function count<U>(m:Map<String, Null<U>>):Int { var n = 0; for (k => v in m) if (v != null) n++; for (v in m) if (v == null) n += 10; return n; }
	static function main() {
		var s:Map<String, Null<String>> = ["a" => "x", "b" => null]; Sys.println(get(s, "a")); Sys.println(get(s, "b")); Sys.println(get(s, "c")); Sys.println(count(s));
		var i:Map<String, Null<Int>> = ["a" => 1, "b" => null]; Sys.println(get(i, "a")); Sys.println(get(i, "b")); Sys.println(count(i)); Sys.println(count(fill(["p", "q"], "z")) + count(fill(["p"], 2)));
	}
}
