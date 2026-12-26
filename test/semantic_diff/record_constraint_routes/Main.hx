typedef Keyed = { var id:Int; }
typedef Titled = { var title:String; }
typedef Counted = { var count:Null<Int>; }
typedef At = { var at:Point; }
class Point { public final x:Int; public final y:Int; public function new(x, y) { this.x = x; this.y = y; } }
class Product { public var id:Int; public function new(id) this.id = id; }
class Book { public var title:String; public function new(t) title = t; }
class Tally { public var count:Null<Int>; public function new(?c:Int) count = c; }
class Spot { public var at:Point; public function new(x, y) at = new Point(x, y); }
class Cell<V> { public var id:Int; public var v:V; public function new(id, v) { this.id = id; this.v = v; } }
interface Store<T> { function put(v:T):Void; function keys():String; }
class Mem<T:Keyed> implements Store<T> { final all:Array<T> = []; public function new() {} public function put(v:T) all.push(v); public function keys() return [for (v in all) v.id].join(","); }
class Shelf<T:Titled> { public final all:Array<T> = []; public function new() {} public function names() return [for (v in all) v.title].join(","); }
class Main {
	static function sum<T:Counted>(items:Array<T>):Int { var n = 0; for (i in items) n += i.count ?? 100; return n; }
	static function xs<T:At>(get:() -> T):Int return get().at.x + get().at.y;
	static function store<T>(s:Store<T>, a:Array<T>):String { for (v in a) s.put(v); return s.keys(); }
	static function main() {
		Sys.println(store(new Mem<Product>(), [new Product(4), new Product(5)]));
		Sys.println(store(new Mem<Cell<String>>(), [new Cell(7, "a"), new Cell(8, "b")]));
		var s = new Shelf<Book>(); s.all.push(new Book("one")); s.all.push(new Book("two")); Sys.println(s.names());
		Sys.println(sum([new Tally(3), new Tally(), new Tally(4)]));
		Sys.println(xs(() -> new Spot(3, 9)));
	}
}
