// A class without a constructor of its own inherits one that builds its parent's text from a number.
class Fault extends haxe.Exception { public final code:Int; public function new(code:Int, ?cause:haxe.Exception) { super('fault $code', cause); this.code = code; } }
class Fatal extends Fault { public function isFatal() return true; }
class Worst extends Fatal { public function new() super(99); }
class Named { public final text:String; public function new(text:String) this.text = text; }
class Numbered extends Named { public function new(n:Int, ?extra:Float) { super('n$n' + (extra == null ? "" : ":" + extra)); } }
class Special extends Numbered {}
class Main { static function main() {
	try throw new Fatal(3) catch (e:Fault) Sys.println(e.message + " " + e.code + " " + Std.isOfType(e, Fatal));
	try throw new Worst() catch (e:haxe.Exception) Sys.println(e.message);
	Sys.println(new Special(4).text + new Special(5, 1.5).text + new Numbered(6).text);
} }
