import declpaths.AliasTypes.UserId as Id;

/**
	Fixture for `DeclarationPathsContract.runAlias`: `import declpaths.AliasTypes.UserId as Id` makes
	Haxe create an alias typedef that prints `declpaths._AliasTypes.Id`, the same path as the private
	typedef `Id` declared in `declpaths.AliasTypes`.
**/
class DeclarationPathsAliasFixture {
	public static var aliasId:Id;

	static function main():Void {
		var privateId = declpaths.AliasTypes.AliasHolder.privateId;
	}
}
