class Log { public static final lines:Array<String> = []; public static function add(s:String):String { lines.push(s); return s; } }
class Zed { public static var v = Log.add("zed"); public static function use() return "z"; }
class Reg { static final byName:Map<String, Int> = []; public static function put(n:String, i:Int):Int { byName[n] = i; Log.add("put " + n); return i; } public static function get(n:String) return byName[n]; }
class PlugB { static final ID = Reg.put("b", 2); public static var late = Zed.v + "!"; }
class PlugA { static final ID = Reg.put("a", 1); static final viaMap = [1, 2].map(n -> Log.add("map " + n)); static final made = { var i = 0; while (i < 2) i++; i; }; }
class Lazy { public static final big = [for (i in 0...3) i * i]; public static final names = ["x" => new Lazy(1)]; final n:Int; public function new(n) this.n = n; }
class Main {
	static var first = Log.add("main first"); static final second = Log.add("main second");
	static var count = 0;
	static final atStart = count;
	static function main() { Log.add("main"); Sys.println(Log.lines.join(",")); Sys.println(Reg.get("a") + " " + Reg.get("b") + " " + PlugB.late + Lazy.big + Lazy.names.exists("x")); first = "q"; count = 5; Sys.println(first + second + atStart); }
}
