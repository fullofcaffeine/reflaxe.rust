enum Mood { Calm; Loud; }
class A { public function new() {} public function f(?n:Int = 1, t:String = "a", m:Mood = Calm, ?r:Float = 0.5, z:Int = 7):String return '$n $t $m $r $z'; public function own():String return f() + "/" + f(3); }
class B extends A { override public function f(?n:Int = 2, t:String = "b", m:Mood = Loud, ?r:Float = 1.5, z:Int = 8):String return "B " + super.f(n, t, m, r, z); }
class C extends B {}
class Main { static function main() { for (o in [new A(), new B(), new C()]) { Sys.println(o.f()); Sys.println(o.f(9)); Sys.println(o.f(9, "x")); Sys.println(o.own()); var g = o.f; Sys.println(g() + "|" + g(4, "q")); } Sys.println(new C().f()); Sys.println(new B().own()); } }
