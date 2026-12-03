/**
	An override can return a narrower class than the method it overrides. When that narrower class
	has subclasses, its value is a Rust trait object, so the result must be upcast where the wider
	method is called (haxe_rust-36ri). Calls through Root, Mid, and Leaf typed values each return
	their own declared type, chained calls keep the narrow type, and `super.dup()` still runs the
	parent body. A nullable override (`Null<Mid>` over `Null<Root>`) keeps null as null, and a method
	value taken from a Mid value calls the narrow override.
**/
class Root {
	public var tag:String;

	public function new(tag:String) {
		this.tag = tag;
	}

	public function dup():Root {
		return new Root(tag + "+r");
	}

	public function describe():String {
		return "Root " + tag;
	}

	public function find(wanted:String):Null<Root> {
		return tag == wanted ? this : null;
	}
}

class Mid extends Root {
	public function new(tag:String) {
		super(tag);
	}

	override public function dup():Mid {
		return new Mid(tag + "+m");
	}

	override public function describe():String {
		return "Mid " + tag;
	}

	public function midName():String {
		return "mid:" + tag;
	}

	override public function find(wanted:String):Null<Mid> {
		var found:Null<Mid> = tag == wanted ? this : null;
		return found;
	}
}

/** Inherits Mid.dup unchanged. **/
class Side extends Mid {
	public function new(tag:String) {
		super(tag);
	}

	override public function describe():String {
		return "Side " + tag;
	}
}

class Leaf extends Mid {
	public function new(tag:String) {
		super(tag);
	}

	override public function dup():Leaf {
		var parent = super.dup();
		return new Leaf(tag + "+l(" + parent.describe() + ")");
	}

	override public function describe():String {
		return "Leaf " + tag;
	}

	public function leafName():String {
		return "leaf:" + tag;
	}
}

/** A concrete class at the bottom: its `dup` returns a plain class reference. **/
class Twig extends Leaf {
	public function new(tag:String) {
		super(tag);
	}

	override public function dup():Twig {
		return new Twig(tag + "+t");
	}

	override public function describe():String {
		return "Twig " + tag;
	}
}

class Main {
	static function main() {
		var roots:Array<Root> = [new Root("a"), new Mid("b"), new Side("c"), new Leaf("d"), new Twig("e")];
		for (r in roots)
			Sys.println("root: " + r.dup().describe() + " / " + r.dup().dup().describe());

		var mids:Array<Mid> = [new Mid("f"), new Side("g"), new Leaf("h"), new Twig("i")];
		for (m in mids) {
			var copy:Mid = m.dup();
			Sys.println("mid: " + copy.describe() + " " + m.dup().midName() + " " + m.dup().dup().midName());
		}

		var leaves:Array<Leaf> = [new Leaf("j"), new Twig("k")];
		for (l in leaves) {
			var copy:Leaf = l.dup();
			Sys.println("leaf: " + copy.leafName() + " " + l.dup().dup().describe() + " " + l.dup().midName());
		}

		var twig = new Twig("m");
		Sys.println("twig: " + twig.dup().dup().describe() + " " + twig.dup().leafName());

		var asMidFound:Mid = new Side("p");
		var asRootFound:Root = asMidFound;
		var hit = asMidFound.find("p");
		var rootHit = asRootFound.find("p");
		Sys.println("nullable: " + (hit == null ? "none" : hit.midName()) + " " + (rootHit == null ? "none" : rootHit.describe()) + " "
			+ (asMidFound.find("x") == null) + " " + (asRootFound.find("x") == null));

		var dupOfMid = asMidFound.dup;
		Sys.println("method value: " + dupOfMid().midName());

		var asRoot:Root = new Leaf("n");
		var asMid:Mid = asRoot.dup() == null ? null : new Side("o");
		Sys.println("mixed: " + asRoot.dup().describe() + " " + asMid.dup().describe());
	}
}
