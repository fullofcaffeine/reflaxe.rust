enum Shade { Dark; Light(n:Int); }
class Main { static function pick(b:Bool):Null<Shade> return b ? Dark : null; static function main() { var s:Null<Shade> = null; Sys.println(s == null); Sys.println(pick(true) == null); s = pick(false); Sys.println(s == null); var t:Shade = Dark; Sys.println(t == null); var u:Shade = Light(2); Sys.println(u != null); } }
