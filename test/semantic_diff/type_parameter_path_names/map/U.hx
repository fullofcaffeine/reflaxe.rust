package map;

/**
	A class whose printed path, `map.U`, is also how Haxe prints the type parameter `U` of a method
	named `map`. The compiler must keep the two apart when it caches Rust types by path.
**/
class U {
	public final label:String;

	public function new(label:String) {
		this.label = label;
	}

	public function toString():String {
		return "U(" + label + ")";
	}
}
