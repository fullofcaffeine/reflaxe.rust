class Shelf {
	public var name:String;
	public var count:Int = 2;
	public function new(name:String) this.name = name;
	public function label():String return name + "/" + count;
	public function grow(by:Int):Int return count += by;
}
class Crate extends Shelf { public var weight:Float = 1.5; }
class Main {
	static function names<T:{var name:String;}>(item:T):String return item.name;
	static function counts<T:{var count:Int;}>(item:T):Int { item.count += 10; return item.count; }
	static function labels<T:{function label():String;}>(item:T):String return item.label();
	static function both<T:{var name:String; function grow(by:Int):Int;}>(item:T):String { item.name += "!"; return item.name + item.grow(1); }
	static function weights<T:{var weight:Float;}>(item:T):Float return item.weight;
	static function show(shelf:Shelf) Sys.println(names(shelf) + " " + counts(shelf) + " " + labels(shelf) + " " + both(shelf) + " " + labels(shelf));
	static function main() {
		show(new Shelf("oak"));
		var crate = new Crate("pine");
		show(crate);
		Sys.println(names(crate) + " " + weights(crate) + " " + both(crate) + " " + crate.label());
		Sys.println(names({name: "loose"}) + " " + counts({count: 1, extra: true}));
	}
}
