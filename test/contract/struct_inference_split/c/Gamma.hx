package c;

class Gamma {
	public static function exists(name:String):Bool {
		return Type.resolveClass(name) != null;
	}
}
