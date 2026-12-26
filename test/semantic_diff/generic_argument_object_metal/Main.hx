class Animal { public final n:String; public function new(n:String) this.n = n; public function say():String return "I am " + n; }
class Dog extends Animal { public function new() super("dog"); override public function say():String return "woof"; public function fetch():String return "stick"; }
interface Tag { function tag():String; }
class Both extends Animal implements Tag { public function new() super("both"); public function tag():String return "#"; }
class Zoo { public function new() {} public function greet<R:Animal>(a:R):R { Sys.println("hi " + a.say()); return a; } public function pair<R>(a:R, b:R):Array<R> return [a, b]; public function same<R:Tag>(t:R):R return t; public function id<R>(r:R):R return r; }
class Main { static function sid<R:Animal>(a:R):R return a; static function sany<R>(a:R):R return a;
	static function main() { var z = new Zoo();
	Sys.println(z.greet(new Animal("cow")).say()); Sys.println(z.greet(new Dog()).fetch()); var a:Animal = new Dog(); Sys.println(z.greet(a).say());
	Sys.println(z.pair(new Animal("x"), a)[1].say()); Sys.println(z.same(new Both()).tag()); var t:Tag = new Both(); Sys.println(z.same(t).tag());
	Sys.println(sid(new Animal("s")).say()); Sys.println(sany(new Animal("q")).say()); Sys.println(z.id(new Animal("i")).say()); var kept:Animal = z.id(new Dog()); Sys.println(kept.say()); } }
