enum Shade { Dark; Light(n:Int); }
class Pal {
	var shades:Array<Shade> = [];
	public var open:Array<Shade> = [Dark];
	public function new() { shades.push(Dark); shades.push(Light(2)); }
	public function missing(i:Int):Bool return shades[i] == null;
	public function there(i:Int):Bool return shades[i] != null;
	public function alias(i:Int):Bool { var s = shades; return s[i] == null; }
	public function computed():String { var i = 0; var out = ""; while (shades[i++] != null) out += i; return out; }
	public function both(i:Int):String return if (shades[i] == null || shades[i + 1] == null) "gap" else "full";
	public function pushThenTest():Bool return shades[shades.push(Dark) - 1] == null;
}
class Main { static function main() { var p = new Pal(); for (i in [0, 1, 2, -1]) Sys.println(p.missing(i) + " " + p.there(i) + " " + p.alias(i) + " " + p.both(i)); Sys.println(p.computed()); Sys.println(p.pushThenTest()); Sys.println((p.open[0] == null) + " " + (p.open[4] == null)); var l:Array<Shade> = [Light(1)]; Sys.println((l[0] != null) + " " + (l[1] != null)); } }
