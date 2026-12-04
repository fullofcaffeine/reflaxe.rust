import aliases.Labels.Tag as Name;
import aliases.Types.UserId as Id;

/**
	Import aliases whose printed paths match private typedefs.

	`import aliases.Types.UserId as Id` makes Haxe create an alias typedef that prints
	`aliases._Types.Id`, the same path as the private typedef `Id = Int` in `aliases.Types`; the alias
	is not one of the program's declarations. Each must keep its own Rust type.
**/
class Main {
	static function value(id:Id):Int {
		return id.value;
	}

	static function main():Void {
		var tag:Name = new Name("tag");
		var first:Id = new Id(5);
		var ids:Array<Id> = [first, new Id(6)];
		var next = aliases.Types.Ledger.next(aliases.Types.Ledger.opening);
		Sys.println(next + value(first) + ids.length);
		Sys.println(aliases.Labels.Directory.describe(tag.text));
		var later:Name = new Name("later");
		Sys.println(later.text + " " + aliases.Labels.Directory.describe("x"));
	}
}
