/**
	A root-package class whose path equals the `@:native("Vec")` path of the framework extern `rust.Vec`, so
	both declarations have the read-log key `.Vec`. The compiler cannot tell from that key which one a
	read was about, so a unit that read it is never reused (haxe_rust-cddt.12).
**/
class Vec {
	public var a:Int;

	var hidden:Int = 2;

	public function new(a:Int) {
		this.a = a;
	}

	public function len():Int
		return a + hidden;
}
