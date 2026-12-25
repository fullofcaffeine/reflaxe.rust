class Main {
	static function one(m:Map<String, Array<{to:String}>>, a:String, b:String) { m[a].push({to: b}); m[b].push({to: a}); }
	static function two(a:String, b:String) { var l = []; l.push({to: b}); l.push({to: b}); return l.length; }
	static function three(a:String, b:String) { var d:Array<{to:String, n:Int}> = []; d.push({to: b, n: 1}); Sys.println(b); d.push({to: a, n: 2}); return d; }
	static function four(m:Map<String, Array<{to:String}>>, a:String, b:String) { for (n in [a, b]) if (!m.exists(n)) m[n] = []; m[a].push({to: b}); m[b].push({to: a}); }
	static function main() { var m = ["x" => [], "y" => []]; one(m, "x", "y"); Sys.println(m["y"][0].to); Sys.println(two("p", "q")); Sys.println(three("p", "q").length); four(m, "x", "z"); Sys.println(m["z"].length); }
}
