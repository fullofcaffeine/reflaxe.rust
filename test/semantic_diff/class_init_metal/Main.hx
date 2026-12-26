class Reg { public static var names:Array<String> = start("names", ["base"]); public static function start<T>(s:String, v:T):T { Sys.println("static " + s); return v; } static function __init__() { Sys.println("init Reg"); } }
class Plug { static var id = Reg.start("id", 4); static function __init__() { var n = id; Sys.println("init Plug " + n); Reg.names.push("plug"); } public static function make() return id; }
class Quiet { public static var ready:Bool; static function __init__() { ready = true; for (i in 0...2) { Sys.println("quiet " + i); } try { throw "x"; } catch (e:String) { Sys.println("caught " + e); } } }
class Main { static var m = Reg.start("m", 1); static function __init__() Sys.println("init Main");
	static function main() { Sys.println("main " + Reg.names.join(",") + Plug.make() + Quiet.ready + m); } }
