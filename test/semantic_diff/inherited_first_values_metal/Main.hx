enum Color { Red; Rgb(r:Int); }

class Log {
	public static function say<T>(name:String, value:T):T {
		Sys.println(name + " " + Std.string(value));
		return value;
	}
}

class Par<T> {
	public var p:T;
	public function new(mk:Void->T) p = mk();
}

class Chi<T> extends Par<T> {
	public var n:Int;
	public function new(mk:Void->T) { super(mk); n = 1; }
}

// Three levels, each with an effect: arguments first, then the oldest parent.
class Top {
	public var a:Int = Log.say("Top.a", 1);
	public var b:String;
	public function new(b:String) this.b = Log.say("Top.b", b);
}
class Mid extends Top {
	public var c:Int = Log.say("Mid.c", 2);
	public var d:String;
	public function new(d:String, n:Int) {
		super(Log.say("Mid super", d + n));
		this.d = Log.say("Mid.d", d);
	}
}
class Low extends Mid {
	public var e:Int = Log.say("Low.e", 3);
	public var f:Int;
	public function new(n:Int) {
		f = n;
		super(Log.say("Low super", "low" + n++), n);
		Sys.println("Low body " + n);
	}
}

// The parent uses the object, so its later statements and the child's wait for it.
class Shown {
	public var x:Int;
	public var y:Int;
	public function new(x:Int) { this.x = x; show("in parent"); y = x + 1; }
	public function show(at:String):Void Sys.println(at + " " + x);
}
class Named extends Shown {
	public var name:String;
	public function new(name:String) { super(name.length); this.name = name; show("in child"); }
	override public function show(at:String):Void Sys.println(at + " " + (name == "four") + " " + x + " " + (y > 0));
}

// A parameter that changes, one that a closure keeps, a default, and a field set twice.
class Counted {
	public var from:Int;
	public var to:Int;
	public var next:Void->Int;
	public var label:String;
	public function new(at:Int, ?label:String = "none") {
		from = at;
		at += 5;
		to = at;
		next = () -> at++;
		this.label = label;
		this.label = this.label + "!";
	}
}
class Twice extends Counted {
	public var items:Array<Int> = [];
	public var tint:Color;
	public function new(at:Int, tint:Color) { super(at * 2); this.tint = tint; items.push(from); }
}

class Pair<A, B> { public var a:A; public var b:B; public function new(a:A, b:B) { this.a = a; this.b = b; } }
class Same<T> extends Pair<T, Array<T>> { public function new(v:T) super(v, [v]); }
class Texts extends Same<String> { public var all:Array<String>; public function new(s:String) { super(s); all = [s, s]; } }

class Early extends Top {
	public var kept:Int;
	public function new(stop:Bool) { super("early"); kept = 1; if (stop) return; kept = 2; }
}

class Main {
	static function main() {
		var c = new Chi(() -> Rgb(3));
		Sys.println(Std.string(c.p) + c.n);
		Sys.println(new Chi(() -> "s").p);
		var low = new Low(7);
		Sys.println([low.a, low.c, low.e, low.f].join(",") + low.b + low.d);
		var named = new Named("four");
		Sys.println(named.name + named.x + named.y);
		var twice = new Twice(4, Red);
		Sys.println([twice.from, twice.to, twice.next(), twice.next()].join(" ") + twice.label + twice.items + twice.tint);
		var same = new Same(5);
		Sys.println(same.a + same.b[0]);
		var texts = new Texts("t");
		Sys.println(texts.a + texts.b + texts.all);
		Sys.println(new Early(true).kept + " " + new Early(false).kept);
	}
}
