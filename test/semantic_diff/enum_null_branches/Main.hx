enum Dir { North; Turn(n:Int); }
enum Tern { A; B(n:Int); }
enum Arm { A; B(n:Int); }
enum Loc { A; B(n:Int); }
enum Nest { A; B(n:Int); }
enum Tried { A; B(n:Int); }
enum Item { A; B(n:Int); }
enum Param { A; B(n:Int); }
enum Late { A; B(n:Int); }
typedef Alias = Tern;
class Main {
	static var none = true;
	static function dir(b:Bool):Dir return b ? null : North;
	static function tern(b:Bool):Alias return if (b) Tern.B(1) else null;
	static function arm(n:Int):Arm return switch (n) { case 0: null; case 1: Arm.A; case _: Arm.B(n); }
	static function loc(b:Bool):Loc { var s = b ? null : Loc.A; return s; }
	static function nest(n:Int):Nest return n > 0 ? (n > 1 ? { Sys.println("two"); null; } : Nest.A) : Nest.B(n);
	static function tried(b:Bool):Tried return try { if (b) throw "x"; Tried.A; } catch (e:String) null;
	static function param(p:Param):String return p == null ? "none" : "" + p;
	static function late(b:Bool):Late { var s; if (b) s = null; else s = Late.B(4); return s; }
	static function main() {
		Sys.println(dir(true) == null); Sys.println(dir(false));
		Sys.println(tern(false) == null); Sys.println(tern(true));
		Sys.println(arm(0) == null); Sys.println(arm(1) + " " + arm(5));
		Sys.println(loc(true) == null); Sys.println(loc(false));
		Sys.println(nest(2) == null); Sys.println(nest(1) + " " + nest(0));
		Sys.println(tried(true) == null); Sys.println(tried(false));
		for (i in 0...2) { var items:Array<Item> = [i == 0 ? null : Item.A, Item.B(i)]; Sys.println(items[0] == null); Sys.println(items); }
		Sys.println(param(none ? null : Param.A)); Sys.println(param(Param.B(2)));
		Sys.println(late(true) == null); Sys.println(late(false));
		Sys.println(switch (dir(true)) { case null: "null"; case North: "north"; case Turn(n): "turn " + n; });
	}
}
