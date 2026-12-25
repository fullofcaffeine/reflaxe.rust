interface Priced { function price(rate:Float = 9.0, ?units:Int):String; }
class Item implements Priced {
	public function new() {}
	public function price(rate:Float = 1.0, ?units:Int):String return "item " + rate + " " + units;
	public function twice():String return price() + "/" + this.price(3);
	public function same(n:Int = 4):Int return n;
	public function flag(on:Bool = false, step:Int = 1):String return on + ":" + step;
}
class Book extends Item {
	public function new() super();
	override public function price(rate:Float = 2.5, ?units:Int):String return "book " + rate + " " + units;
	override public function flag(on:Bool = true, step:Int = 1):String return "book " + super.flag(on, step);
}
class Rare extends Book {
	public function new() super();
	override public function same(n:Int = 4):Int return n * 2;
}
class Old extends Rare {
	public function new() super();
	override public function price(rate:Float = 0.5, ?units:Int):String return "old " + super.price(rate, units);
}
class Main {
	static var made = 0;
	static function make(i:Int):Item { made++; return i == 0 ? new Item() : i == 1 ? new Book() : i == 2 ? new Rare() : new Old(); }
	static function rate(b:Bool):Null<Float> return b ? 7.5 : null;
	static function main() {
		for (i in 0...4) {
			var a = make(i);
			Sys.println(a.price() + " | " + a.price(4) + " | " + a.price(4, 2) + " | " + a.twice());
			Sys.println(a.same() + " " + a.flag() + " " + a.flag(true) + " " + a.flag(5));
			Sys.println(a.price(rate(false)) + " | " + a.price(rate(true)));
			var f = a.price;
			Sys.println(f() + " | " + f(6));
			var p:Priced = a;
			Sys.println(p.price());
		}
		made = 0;
		Sys.println(make(3).price() + " " + made);
		var book:Book = new Old();
		Sys.println(book.price());
		Sys.println(new Old().price());
	}
}
