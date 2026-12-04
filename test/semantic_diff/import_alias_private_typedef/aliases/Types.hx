package aliases;

class Types {}

class UserId {
	public final value:Int;

	public function new(value:Int) {
		this.value = value;
	}
}

/** Prints `aliases._Types.Id`, like `Main`'s `import aliases.Types.UserId as Id`. **/
private typedef Id = Int;

class Ledger {
	public static var opening:Id = 3;

	public static function next(current:Id):Id {
		var following:Id = current + 1;
		return following;
	}
}
