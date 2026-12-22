interface Speaker {
	function speak():String;
}

class Pet implements Speaker {
	public var name:String;

	public function new(name:String)
		this.name = name;

	public function speak():String
		return name + "?";
}

class Dog extends Pet {
	public function new()
		super("dog");

	override public function speak():String
		return name + "!";
}

typedef Required = {pet:Pet, voice:Speaker};
typedef Optional = {?pet:Pet, ?voice:Speaker};
typedef Nullable = {pet:Null<Pet>, voice:Null<Speaker>};

/** Class and interface values in records reached through required and nullable types (haxe_rust-rehc). **/
class Main {
	static function fill(target:Optional):Void {
		target.pet = new Dog();
		target.voice = target.pet;
	}

	static function fillNullable(target:Nullable, pet:Null<Pet>):Void {
		target.pet = pet;
		target.voice = pet;
	}

	static function show(target:Required):String
		return target.pet.speak() + target.voice.speak() + target.pet.name;

	static function showOptional(target:Optional):String
		return target.pet == null ? "none" : target.pet.speak() + (target.voice == null ? "-" : target.voice.speak());

	static function main():Void {
		var required:Required = {pet: new Pet("cat"), voice: new Dog()};
		Sys.println(show(required));
		fill(required);
		Sys.println(show(required));
		Sys.println(required.pet == required.voice);
		fillNullable(required, new Pet("bird"));
		Sys.println(show(required) + showOptional(required));
		required.pet = new Dog();
		Sys.println(show(required) + showOptional(required));
		required.pet.name = "changed";
		Sys.println(showOptional(required));

		var optional:Optional = {};
		Sys.println(showOptional(optional));
		fill(optional);
		Sys.println(showOptional(optional));
		optional.voice = null;
		Sys.println(showOptional(optional));

		fillNullable(required, null);
		Sys.println(showOptional(required));
		var failed = "none";
		try {
			Sys.println(required.pet.name);
		} catch (e:haxe.Exception) {
			failed = "caught";
		}
		Sys.println(failed);
	}
}
