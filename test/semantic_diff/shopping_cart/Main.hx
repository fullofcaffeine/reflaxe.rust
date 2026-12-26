using StringTools;
using Lambda;
abstract Money(Int) {
	public inline function new(cents:Int) this = cents;
	@:op(A + B) static function add(a:Money, b:Money):Money return new Money(a.cents() + b.cents());
	@:op(A * B) @:commutative static function times(a:Money, n:Int):Money return new Money(a.cents() * n);
	@:op(A < B) static function less(a:Money, b:Money):Bool return a.cents() < b.cents();
	@:from static function ofFloat(f:Float):Money return new Money(Math.round(f * 100));
	@:to public function toString():String { var c = this % 100; return "$" + Std.int(this / 100) + "." + (c < 10 ? "0" : "") + c; }
	public inline function cents():Int return this;
}
typedef Item = { final name:String; final price:Money; final ?tags:Array<String>; var count:Int; }
enum Discount { Percent(p:Int); Flat(m:Money); Buy(n:Int, free:Int); Both(a:Discount, b:Discount); }
class Cart {
	public final items:Map<String, Item> = [];
	public var total(get, never):Money;
	var discounts:Array<{tag:String, how:Discount}> = [];
	public function new() {}
	public function add(name:String, price:Money, count = 1, ?tags:Array<String>):Cart {
		switch (items[name]) { case null: var made:Item = {name: name, price: price, count: count, tags: tags}; items[name] = made; case item: item.count += count; }
		return this;
	}
	public function discount(tag:String, how:Discount):Cart { discounts.push({tag: tag, how: how}); return this; }
	static function apply(how:Discount, price:Money, count:Int):Money return switch (how) {
		case Percent(p) if (p >= 100): new Money(0);
		case Percent(p): new Money(Std.int(price.cents() * count * (100 - p) / 100));
		case Flat(m): price * count < m ? new Money(0) : new Money((price * count).cents() - m.cents());
		case Buy(n, free): price * (count - Std.int(count / (n + free)) * free);
		case Both(a, b): apply(b, apply(a, price, count), 1);
	}
	public function line(item:Item):Money {
		var best = item.price * item.count;
		for (d in discounts) if (item.tags != null && item.tags.contains(d.tag)) { var m = apply(d.how, item.price, item.count); if (m < best) best = m; }
		return best;
	}
	function get_total():Money return items.fold((item, sum:Money) -> sum + line(item), new Money(0));
	public function print():Void {
		var names = [for (n in items.keys()) n]; names.sort(Reflect.compare);
		for (n in names) { var i = items[n]; Sys.println(n.rpad(".", 10) + ('' + i.count).lpad(" ", 3) + " x " + (i.price : String).lpad(" ", 7) + " = " + line(i)); }
		Sys.println("total " + total);
	}
}
class Main {
	static function main() {
		var cart = new Cart().add("apple", 0.35, 6, ["fruit"]).add("bread", 2.5).add("pear", 0.6, 3, ["fruit", "sale"]).add("apple", 0.35, 2);
		cart.print();
		cart.discount("fruit", Buy(2, 1)).discount("sale", Both(Percent(50), Flat(0.25)));
		cart.print();
		var byTag = new Map<String, Array<String>>();
		for (i in cart.items) for (t in (i.tags ?? ["none"])) { if (!byTag.exists(t)) byTag[t] = []; byTag[t].push(i.name); }
		var keys = [for (k in byTag.keys()) k]; keys.sort(Reflect.compare);
		for (k in keys) { byTag[k].sort(Reflect.compare); Sys.println(k + ": " + byTag[k].join("/")); }
	}
}
