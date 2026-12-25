enum Shade { Light; Dark; Mix(a:Int); }
class Paint {
	public var shade:Shade;
	public function new(shade:Shade = Dark) this.shade = shade;
	public function with(?s:Shade = Light, n:Int = 2):String return Std.string(s) + n;
}
class Main {
	static function plain(x:Shade = Dark):String return switch (x) { case Light: "light"; case Dark: "dark"; case Mix(a): "mix" + a; }
	static var none:Shade = null;
	static function main() {
		Sys.println(plain(null) + " " + plain(none) + " " + new Paint(none).shade + " " + new Paint().with(none, 4));
		var g = plain; Sys.println(g(none));
		Sys.println(plain() + " " + plain(Light) + " " + plain(Mix(3)));
		Sys.println(new Paint().shade + " " + new Paint(Mix(1)).shade);
		var p = new Paint(); Sys.println(p.with() + " " + p.with(5) + " " + p.with(Dark, 1));
		var f = function(s:Shade = Dark) return Std.string(s); Sys.println(f() + " " + f(Light));
	}
}
