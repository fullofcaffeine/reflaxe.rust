enum Color {
	Red;
	Mix(amount:Int);
}

class Box {
	public var name:String;

	public function new(name:String)
		this.name = name;
}

/** Records that generic code builds around a nullable value (haxe_rust-y8as). **/
class Main {
	static function record<T>(value:Null<T>):{value:Null<T>} {
		return {value: value};
	}

	static function main():Void {
		var missingInt:Null<Int> = null;
		var missingText:Null<String> = null;
		var missingBox:Null<Box> = null;
		var number = record(1);
		Sys.println(number.value);
		number.value += 2;
		Sys.println(number.value);
		var noNumber = record(missingInt);
		Sys.println(noNumber.value == null);
		noNumber.value = 4;
		Sys.println(noNumber.value);
		Sys.println(record(1.5).value + 1);
		Sys.println(record(true).value);
		var text = record("text");
		Sys.println(text.value + "!");
		var noText = record(missingText);
		Sys.println(noText.value == null);
		var box = new Box("box");
		var boxed = record(box);
		boxed.value.name += "ed";
		Sys.println(box.name);
		var noBox = record(missingBox);
		Sys.println(noBox.value == null);
		Sys.println(record(Mix(3)).value);
		var items = record([1, 2]);
		items.value.push(3);
		Sys.println(items.value.length);
	}
}
