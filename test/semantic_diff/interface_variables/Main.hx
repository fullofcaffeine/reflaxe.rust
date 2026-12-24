interface Leveled {
	var level(default, null):Int;
	var count:Int;
	var label:String;
}

interface Named<T> {
	var tags:Array<T>;
	var first(get, never):T;
}

interface Tuned extends Leveled extends Named<String> {
	var volume(get, set):Int;
	var other:Null<Leveled>;
	var note:Null<Int>;
	function describe():String;
}

class Plain implements Leveled {
	public var level(default, null) = 7;
	public var count = 0;
	public var label = "plain";
	public function new() {}
}

class Horn implements Tuned {
	public var level(default, null) = 3;
	public var count = 1;
	public var label = "horn";
	public var tags:Array<String> = ["x"];
	public var first(get, never):String;
	public var volume(get, set):Int;
	public var other:Null<Leveled>;
	public var note:Null<Int>;
	var stored = 5;
	public function new() {}
	function get_first():String return tags[0];
	function get_volume():Int return stored;
	function set_volume(value:Int):Int return stored = value > 10 ? 10 : value;
	public function describe():String return label + level + "/" + count + "/" + stored;
}

class Tuba extends Horn {
	public function new() { super(); label = "tuba"; }
	override function get_volume():Int return stored * 2;
}

class Bag<T> implements Named<T> {
	public var tags:Array<T>;
	public var first(get, never):T;
	public function new(tags:Array<T>) this.tags = tags;
	function get_first():T return tags[0];
}

class Main {
	static function bump(item:Leveled):Int {
		item.count = 4;
		item.count += 2;
		item.count++;
		item.label += "!";
		return item.count + item.level;
	}
	static function firstOf<T>(named:Named<T>):T return named.first;
	static function levelOf<T:Leveled>(item:T):String return item.label + item.level;

	static function main() {
		var plain:Leveled = new Plain();
		Sys.println(bump(plain) + " " + plain.label + " " + plain.count);
		var horn = new Horn();
		var tuned:Tuned = horn;
		Sys.println(bump(tuned));
		Sys.println(tuned.describe());
		tuned.volume = 8;
		Sys.println(tuned.volume);
		Sys.println(tuned.volume = 50);
		Sys.println(tuned.volume -= 3);
		Sys.println(tuned.volume++ + " " + tuned.volume);
		Sys.println(tuned.other == null);
		tuned.other = plain;
		Sys.println(tuned.other.label + " " + (tuned.other == plain));
		Sys.println(tuned.note);
		tuned.note = 3;
		Sys.println(tuned.note);
		tuned.tags.push("y");
		Sys.println(horn.tags + " " + tuned.first + " " + tuned.tags.length);
		var tuba:Tuned = new Tuba();
		tuba.volume = 2;
		Sys.println(tuba.volume + " " + tuba.label);
		Sys.println(firstOf(new Bag([9, 8])));
		var named:Named<String> = new Bag(["n"]);
		Sys.println(named.first + named.tags.length);
		Sys.println(levelOf(horn) + " " + levelOf(plain));
		var all:Array<Leveled> = [horn, plain];
		var total = 0;
		for (item in all) total += item.level * item.count;
		Sys.println(total);
	}
}
