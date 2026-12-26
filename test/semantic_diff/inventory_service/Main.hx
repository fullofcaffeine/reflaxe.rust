// A small inventory service: ids as an abstract, repository interface, events, paging, validation.
abstract Id<T>(Int) from Int to Int { public inline function new(v) this = v; public function toString() return "#" + this; }
typedef Entity<T> = { final id:Id<T>; }
class Product { public final id:Id<Product>; public var title:String; public var stock(default, set):Int; public var onStock:Null<(Int, Int) -> Void>; public function new(id, title, stock) { this.id = id; this.title = title; this.stock = stock; } function set_stock(v:Int):Int { var old = stock; stock = v < 0 ? 0 : v; if (onStock != null && old != stock) onStock(old, stock); return stock; } }
interface Repo<T> { function find(id:Id<T>):Null<T>; function all(?filter:T->Bool):Array<T>; function save(v:T):Void; }
class MemRepo<T:Entity<T>> implements Repo<T> { final data = new Map<Int, T>(); final order:Array<Int> = []; public function new() {} public function find(id:Id<T>):Null<T> return data[id]; public function all(?filter:T->Bool):Array<T> { var r = [for (i in order) data[i]]; return filter == null ? r : r.filter(filter); } public function save(v:T) { var id:Int = v.id; if (!data.exists(id)) order.push(id); data[id] = v; } }
enum Outcome<T> { Ok(v:T); Err(errors:Array<String>); }
class Rules<T> { final rules:Array<{msg:String, ok:T->Bool}> = []; public function new() {} public function need(msg, ok:T->Bool):Rules<T> { rules.push({msg: msg, ok: ok}); return this; } public function check(v:T):Outcome<T> { var bad = [for (r in rules) if (!r.ok(v)) r.msg]; return bad.length == 0 ? Ok(v) : Err(bad); } }
typedef Page<T> = { items:Array<T>, page:Int, pages:Int, ?next:Int }
class Service { final repo:Repo<Product>; final rules = new Rules<{title:String, stock:Int}>().need("title is empty", p -> StringTools.trim(p.title) != "").need("stock is negative", p -> p.stock >= 0); var nextId = 1; public final audit:Array<String> = []; public function new(repo) this.repo = repo;
	public function create(title:String, stock = 0):Outcome<Product> return switch (rules.check({title: title, stock: stock})) { case Ok(d): var p = new Product(nextId++, d.title, d.stock); p.onStock = (a, b) -> audit.push(p.title + ":" + a + "->" + b); repo.save(p); Ok(p); case Err(e): Err(e); }
	public function page(n:Int, size:Int):Page<Product> { var all = repo.all(p -> p.stock > 0); all.sort((a, b) -> a.title < b.title ? -1 : a.title > b.title ? 1 : 0); var pages = Math.ceil(all.length / size); var r:Page<Product> = {items: all.slice((n - 1) * size, n * size), page: n, pages: pages}; if (n < pages) r.next = n + 1; return r; }
	public function take(id:Id<Product>, n:Int):Int { var p = repo.find(id); if (p == null) throw "no " + id.toString(); return p.stock -= n; } }
class Main { static function main() {
	var s = new Service(new MemRepo<Product>()); for (d in [{t: "pen", n: 5}, {t: "ink", n: 1}, {t: " ", n: -1}, {t: "cup", n: 9}, {t: "bag", n: 0}]) switch (s.create(d.t, d.n)) { case Ok(p): Sys.println(p.id.toString() + p.title); case Err(e): Sys.println(e.join("; ")); }
	Sys.println(s.take(1, 2) + " " + s.take(2, 7)); try s.take(77, 1) catch (e:String) Sys.println(e); var n:Null<Int> = 1; while (n != null) { var p = s.page(n, 1); Sys.println(p.page + "/" + p.pages + " " + p.items.map(i -> i.title + i.stock).join(",")); n = p.next; } Sys.println(s.audit.join(" "));
} }
