package declpaths;

class AliasTypes {}

class UserId {
	public function new() {}
}

/** Prints `declpaths._AliasTypes.Id`, like the import alias in `DeclarationPathsAliasFixture`. **/
private typedef Id = Int;

class AliasHolder {
	public static var privateId:Id = 0;
}
