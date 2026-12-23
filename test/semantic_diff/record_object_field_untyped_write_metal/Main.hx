interface Named {
	function label():String;
}

class Pet implements Named {
	public var id:Int;

	public function new(id:Int)
		this.id = id;

	public function label():String
		return "pet" + id;
}

class Dog extends Pet {
	override public function label():String
		return "dog" + id;
}

typedef Home = {pet:Pet};

/** A record field written through `Dynamic` reads back as the declared class (haxe_rust-6b5u). **/
class Main {
	static function main():Void {
		var home:Home = {pet: new Pet(1)};
		var open:Dynamic = home; // dynamic-usage-guard: allow The untyped write is what this program tests.
		open.pet = new Dog(2);
		Sys.println(home.pet.label());
		open.pet = new Dog(3);
		Sys.println(home.pet.label());
		home.pet.id = 4;
		Sys.println(home.pet.label());
		open.pet = new Pet(5);
		Sys.println(home.pet.label());

		var badge:{owner:Named} = {owner: home.pet};
		var openBadge:Dynamic = badge; // dynamic-usage-guard: allow The untyped write is what this program tests.
		openBadge.owner = new Dog(6);
		Sys.println(badge.owner.label());

		var maybe:{pet:Null<Pet>} = {pet: null};
		(maybe : Dynamic).pet = new Dog(7); // dynamic-usage-guard: allow The untyped write is what this program tests.
		Sys.println(maybe.pet.label());

		var untyped_:Dynamic = {pet: new Dog(8)}; // dynamic-usage-guard: allow The untyped record is what this program tests.
		var typed:Home = untyped_;
		Sys.println(typed.pet.label());

		var narrow:{final pet:Dog;} = {pet: new Dog(9)};
		var wide:{final pet:Pet;} = narrow;
		Sys.println(wide.pet.label());
	}
}
