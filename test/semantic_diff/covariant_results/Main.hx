// Methods that return a more exact type than the interface or parent class promises.
interface Named { function title():String; }
interface Copy extends Named { function copy():Copy; function maybe(yes:Bool):Null<Named>; }

class Item implements Copy {
	final name:String;
	public function new(name) this.name = name;
	public function title():String return name;
	public function copy():Item return new Item(name + "'");
	public function maybe(yes:Bool):Null<Item> return yes ? this : null;
}

class Book extends Item {
	public function new(name) super("book " + name);
	override public function copy():Book return new Book(name);
	override public function maybe(yes:Bool):Null<Book> return yes ? new Book("other") : null;
	public function pages():Int return name.length;
}

class Comic extends Book {
	override public function copy():Comic return new Comic("c");
}

class Factory { public function new() {} public function make():Named return new Item("plain"); }
class BookFactory extends Factory { override public function make():Book return new Book("made"); }
class ItemFactory extends Factory { override public function make():Copy return new Comic("copied"); }

class Main {
	static function main() {
		var all:Array<Copy> = [new Item("a"), new Book("b"), new Comic("x")];
		for (c in all) {
			Sys.println(c.copy().title() + " " + (c.maybe(false) == null));
			Sys.println(c.maybe(true).title());
		}
		var items:Array<Item> = [new Item("i"), new Comic("y")];
		for (i in items)
			Sys.println(i.copy().title());
		Sys.println(new Book("p").copy().pages());
		for (f in [new Factory(), new BookFactory(), new ItemFactory()])
			Sys.println(f.make().title());
	}
}
