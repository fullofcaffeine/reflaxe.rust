// inventory: classes, interfaces, maps, sorting, string formatting
enum Status { Active; Suspended(reason:String); Closed(at:Date, by:Null<String>); }
interface Priced { var price(get, never):Float; function describe():String; }
abstract Money(Int) from Int { public inline function new(v:Int) this = v; @:op(A + B) static function add(a:Money, b:Money):Money return new Money(a.raw() + b.raw()); public inline function raw():Int return this; @:to public function toString():String return "$" + Std.int(this / 100) + "." + StringTools.lpad("" + this % 100, "0", 2); }
class Product implements Priced {
	static var nextId = 1;
	public final id:Int; public var name(default, null):String; public var tags:Array<String> = []; public var price(get, never):Float; var cents:Money;
	public var status:Status = Active;
	public function new(name:String, cents:Money) { id = nextId++; this.name = name; this.cents = cents; }
	function get_price() return cents.raw() / 100;
	public function describe() return '#$id $name ${cents.toString()} [${tags.join("|")}]' + switch status { case Active: ""; case Suspended(r): ' ($r)'; case Closed(_, by): " closed by " + (by == null ? "nobody" : by); };
	public function tag(...names:String):Product { for (n in names) tags.push(n); return this; }
}
class Store {
	final byName = new Map<String, Product>(); final counts:Map<Int, Int> = [];
	public function new() {}
	public function add(p:Product, count = 1) { byName[p.name] = p; counts[p.id] = (counts.exists(p.id) ? counts[p.id] : 0) + count; return this; }
	public function find(name:String):Null<Product> return byName[name];
	public function total():Float { var t = 0.0; for (p in byName) t += p.price * counts[p.id]; return t; }
	public function sorted(by:(Product, Product) -> Int):Array<Product> { var a = [for (p in byName) p]; a.sort(by); return a; }
}
class Main { static function main() {
	var s = new Store().add(new Product("pear", 250).tag("fruit", "green"), 4).add(new Product("nail", 5), 1000).add(new Product("lamp", 1999).tag("home"));
	s.find("nail").status = Suspended("recall"); s.find("lamp").status = Closed(new Date(2020, 0, 2, 3, 4, 5), null); s.add(s.find("pear"), 2);
	for (p in s.sorted((a, b) -> Reflect.compare(a.name, b.name))) Sys.println(p.describe());
	for (i => p in s.sorted((a, b) -> a.price < b.price ? 1 : a.price > b.price ? -1 : 0)) Sys.println(i + ":" + p.name);
	Sys.println(s.total()); Sys.println(s.find("none")?.name ?? "missing"); var m:Money = 5; Sys.println(m + new Money(200)); var pr:Priced = s.find("pear"); Sys.println(pr.price);
	switch s.find("lamp").status { case Closed(d, _): Sys.println(d.toString() + " " + d.getMonth()); case _: }
} }
