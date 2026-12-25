// A small bank with transactions, a result enum, rollback and a report.
using Lambda;
using StringTools;

enum Result<T, E> { Ok(value:T); Err(error:E); }
enum BankError { NoFunds(missing:Int); NoAccount(id:String); Frozen; }

class ResultTools {
	public static function map<T, U, E>(r:Result<T, E>, f:T->U):Result<U, E> return switch r { case Ok(v): Ok(f(v)); case Err(e): Err(e); }
	public static function then<T, U, E>(r:Result<T, E>, f:T->Result<U, E>):Result<U, E> return switch r { case Ok(v): f(v); case Err(e): Err(e); }
	public static function or<T, E>(r:Result<T, E>, fallback:T):T return switch r { case Ok(v): v; case Err(_): fallback; }
}

class Account {
	public final id:String;
	public var balance(default, null):Int = 0;
	public var frozen = false;
	final history:Array<{kind:String, amount:Int}> = [];
	public function new(id, ?start:Int) { this.id = id; if (start != null) deposit(start); }
	public function deposit(n:Int) { balance += n; history.push({kind: "in", amount: n}); return this; }
	public function withdraw(n:Int):Result<Account, BankError> {
		if (frozen) return Err(Frozen);
		if (n > balance) return Err(NoFunds(n - balance));
		balance -= n; history.push({kind: "out", amount: n}); return Ok(this);
	}
	public function statement() return [for (h in history) '${h.kind.rpad(" ", 4)}${Std.string(h.amount).lpad(" ", 6)}'].join("|");
	public function snapshot() { var b = balance, len = history.length; return () -> { balance = b; history.resize(len); }; }
}

class Bank {
	final accounts:Map<String, Account> = [];
	public function new() {}
	public function open(id:String, ?start:Int) { var a = new Account(id, start); accounts[id] = a; return a; }
	public function get(id:String):Result<Account, BankError> { var a = accounts[id]; return a == null ? Err(NoAccount(id)) : Ok(a); }
	public function transfer(from:String, to:String, n:Int):Result<Int, BankError> {
		return ResultTools.then(get(from), a -> ResultTools.then(get(to), b -> ResultTools.map(a.withdraw(n), _ -> b.deposit(n).balance)));
	}
	public function atomic(ids:Array<String>, work:Void->Bool):Bool {
		var undo = [for (id in ids) switch get(id) { case Ok(a): a.snapshot(); case Err(_): () -> {}; }];
		if (work()) return true;
		for (u in undo) u();
		return false;
	}
}

class Main {
	static function describe(r:Result<Int, BankError>) return switch r {
		case Ok(n) if (n > 100): 'rich $n';
		case Ok(n): 'ok $n';
		case Err(NoFunds(m)): 'missing $m';
		case Err(NoAccount(id)): 'no account "$id"';
		case Err(Frozen): "frozen";
	}
	static function main() {
		var bank = new Bank();
		var ann = bank.open("ann", 100), bob = bank.open("bob");
		Sys.println(describe(bank.transfer("ann", "bob", 30)));
		Sys.println(describe(bank.transfer("ann", "bob", 90)));
		Sys.println(describe(bank.transfer("ann", "zoe", 1)));
		bob.frozen = true;
		Sys.println(describe(bank.transfer("bob", "ann", 1)));
		bob.deposit(80);
		bob.frozen = false;
		Sys.println(describe(bank.transfer("bob", "ann", 50)));
		Sys.println(bank.atomic(["ann", "bob"], () -> { bank.transfer("ann", "bob", 20); return bank.transfer("ann", "bob", 5000).match(Ok(_)); }));
		Sys.println(ann.balance + " " + bob.balance);
		Sys.println(ann.statement());
		Sys.println(bob.statement());
		Sys.println(ResultTools.or(bank.transfer("x", "y", 1), -1));
		Sys.println(ResultTools.or(ResultTools.map(bank.get("bob"), a -> a.id.toUpperCase()), "?"));
	}
}
