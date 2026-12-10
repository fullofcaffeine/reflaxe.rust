package incr;

/**
	Looks a class up by a constant name that no class has until the step "add a value-struct candidate in a
	new module" adds `incr.Extent`. From then on this class's value-struct body walk rejects `Extent`,
	although Haxe does not type this class again: its saved walk must not hold. Never edited.
**/
class Lookup {
	public static function found():Bool {
		return Type.resolveClass("incr.Extent") != null;
	}
}
