/**
	A base class whose methods share one Rust trait body calls its own methods named `eq` and `clone`,
	which Rust's own traits also define (haxe_rust-igkk with haxe_rust-h1s7 and haxe_rust-t5jx). The calls
	must reach the Haxe methods and see the child's override. Object comparison stays by identity, and a
	type test on `this` inside an inherited method sees the real class.
**/
class Base {
	public var id:Int;
	public function new(id:Int) this.id = id;
	public function eq(o:Base):Bool return id == o.id;
	public function clone():Base return new Base(id);
	public function same():Bool return this.eq(clone());
	public function isChild():Bool return Std.isOfType(this, Child);
	public function toString():String return "Base" + id;
}
class Child extends Base {
	public function new(id:Int) super(id);
	override public function clone():Base return new Child(id + 1);
}
class Main {
	static function main() {
		var a:Base = new Child(1); var b:Base = new Base(1); var c = a;
		Sys.println(a.same() + " " + b.same() + " " + a.eq(b));
		Sys.println((a == b) + " " + (a == c));
		Sys.println(a.isChild() + " " + b.isChild());
		Sys.println(Std.string(a) + " " + a.clone());
	}
}
