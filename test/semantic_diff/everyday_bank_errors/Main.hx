import haxe.Exception;
class AppError extends Exception { public final code:Int; public function new(message:String, code:Int, ?previous:Exception) { super(message, previous); this.code = code; } }
class NotFound extends AppError { public final id:String; public function new(id:String, ?previous:Exception) { super('no item $id', 404, previous); this.id = id; } }
interface Repository<T:{final id:String;}> { function find(id:String):T; function save(item:T):Void; function all():Iterable<T>; }
class MemoryRepository<T:{final id:String;}> implements Repository<T> {
	final items = new Map<String, T>(); final order:Array<String> = [];
	public function new() {}
	public function find(id:String):T { var item = items[id]; if (item == null) throw new NotFound(id); return item; }
	public function save(item:T):Void { if (!items.exists(item.id)) order.push(item.id); items[item.id] = item; }
	public function all():Iterable<T> return [for (id in order) items[id]];
}
class CachedRepository<T:{final id:String;}> implements Repository<T> {
	final inner:Repository<T>; final cache:Map<String, T> = []; public var hits = 0;
	public function new(inner) this.inner = inner;
	public function find(id:String):T { if (cache.exists(id)) { hits++; return cache[id]; } return cache[id] = inner.find(id); }
	public function save(item:T):Void { cache.remove(item.id); inner.save(item); }
	public function all() return inner.all();
}
class Account { public final id:String; public var balance(default, set):Float; public var history:Array<Float> = [];
	public function new(id, balance) { this.id = id; this.balance = balance; }
	function set_balance(value:Float):Float { if (value < 0) throw new AppError('$id would have $value', 409); history.push(value); return balance = value; } }
class Bank {
	final accounts:Repository<Account>;
	public function new(accounts) this.accounts = accounts;
	public function transfer(from:String, to:String, amount:Float):Float {
		var source = accounts.find(from), target = accounts.find(to);
		var before = source.balance;
		try { target.balance += amount; source.balance -= amount; } catch (e:AppError) { target.balance -= amount; throw new AppError("transfer failed", 500, e); }
		return before - source.balance;
	}
}
class Main {
	static function attempt(name:String, run:()->Float) {
		var text = try Std.string(run()) catch (e:NotFound) 'missing ${e.id} (${e.code})' catch (e:AppError) e.message + " " + e.code + " because " + (e.previous?.message ?? "nothing") catch (e:Exception) "other " + e.message;
		Sys.println(name + ": " + text);
	}
	static function main() {
		var cached = new CachedRepository<Account>(new MemoryRepository<Account>());
		for (a in [new Account("ann", 100), new Account("bob", 20.5)]) cached.save(a);
		var bank = new Bank(cached);
		attempt("fine", () -> bank.transfer("ann", "bob", 30));
		attempt("poor", () -> bank.transfer("bob", "ann", 300));
		attempt("none", bank.transfer.bind("bob", "eve", 1));
		attempt("text", () -> throw "plain");
		for (a in cached.all()) Sys.println(a.id + " " + a.balance + " " + a.history);
		Sys.println(cached.hits);
	}
}
