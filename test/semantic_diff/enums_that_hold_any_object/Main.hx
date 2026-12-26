interface Part { function name():String; }
class Leaf implements Part { final n:String; public function new(n) this.n = n; public function name() return n; }
class Animal { public function new() {} public function cry() return "?"; }
class Cat extends Animal { override function cry() return "meow"; }
class Holder { public final parts:Array<Part> = []; public var first:Part; public var pet:Animal; public var act:Int->Int = i -> i + 1; public var maybe:Null<Part>; public final byName:Map<String, Part> = []; public dynamic function hook(s:String):String return s; public function new(p, a) { first = p; pet = a; parts.push(p); byName["x"] = p; } }
class Pair<T> { public final a:T; public final f:T->String; public final all:Array<T->String> = []; public function new(a, f) { this.a = a; this.f = f; all.push(f); } }
enum Msg { Quit; Hold(h:Holder); Two(p:Pair<Holder>, n:Int); Many(hs:Array<Holder>, by:Map<Int, Pair<Int>>); Rec(m:Msg, r:{h:Holder, ?g:Void->Void}); }
class Main {
	static function show(m:Msg):String return switch (m) { case Quit: "quit"; case Hold(h): h.first.name() + h.pet.cry() + h.act(1) + h.hook("k") + (h.maybe == null) + h.byName["x"].name(); case Two(p, n): p.f(p.a) + n; case Many(hs, by): hs.length + by[3].all[0](4); case Rec(m, r): "(" + show(m) + ")" + r.h.parts.length; }
	static function main() { var h = new Holder(new Leaf("l"), new Cat()); for (m in [Quit, Hold(h), Two(new Pair(h, h -> h.pet.cry()), 2), Many([h, h], [3 => new Pair(1, i -> "i" + i)]), Rec(Hold(h), {h: h})]) Sys.println(show(m)); }
}
