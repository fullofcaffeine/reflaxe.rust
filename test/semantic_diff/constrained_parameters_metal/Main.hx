interface Ping { function ping():String; }
interface Loud extends Ping { var level(default, null):Int; function shout():String; }
interface Ranked<T> { function rank(other:T):Int; }

class Base {
	public var name:String;
	public var hits = 0;
	public var title(get, never):String;
	public function new(name:String) this.name = name;
	function get_title():String return "<" + name + ">";
	public function who():String return "base " + name;
}

class Child extends Base implements Ping {
	override public function who():String return "child " + name;
	public function ping():String return name + "?";
}

class Horn implements Loud {
	public var level(default, null) = 3;
	public function new() {}
	public function ping():String return "horn";
	public function shout():String return "HORN";
}

class Card implements Ranked<Card> {
	public var value:Int;
	public function new(value:Int) this.value = value;
	public function rank(other:Card):Int return value - other.value;
}

class Cell<T> implements Ping {
	var held:T;
	public function new(held:T) this.held = held;
	public function ping():String return "cell " + held;
}

class Kennel<T:Ping> {
	var items:Array<T> = [];
	public function new() {}
	public function add(item:T):Kennel<T> { items.push(item); return this; }
	public function all():String return [for (item in items) item.ping()].join(",");
	public function first():Ping return items[0];
	public function last():T return items[items.length - 1];
}

class Register<T:Base> {
	public var item:T;
	public function new(item:T) this.item = item;
	public function mark(by:Int):Int { item.hits += by; item.hits++; item.name = item.name + "!"; return item.hits; }
	public function text():String return item.who() + " " + item.title + " " + item.name;
	public function base():Base return item;
}

class Main {
	static function call<T:Ping>(value:T):String return value.ping() + "/" + value.ping();
	static function pass<T:Loud>(value:T):String return value.shout() + call(value);
	static function best<T:Ranked<T>>(items:Array<T>):T {
		var found = items[0];
		for (item in items) if (item.rank(found) > 0) found = item;
		return found;
	}
	static function label<T:{name:String}>(value:T):String return "name " + value.name;
	static function show(base:Base):String return base.who();
	static function outer<T:Base>(value:T):String return show(value);
	static function each<T:Ping>(items:Array<T>, use:Ping->Void):Void for (item in items) use(item);

	static function main() {
		var child = new Child("c");
		var kennel = new Kennel<Child>().add(child).add(new Child("d"));
		Sys.println(kennel.all() + " " + kennel.first().ping() + " " + kennel.last().who());
		var mixed = new Kennel<Ping>().add(child).add(new Horn()).add(new Cell(4));
		Sys.println(mixed.all());
		Sys.println(call(child) + " " + call(new Horn()) + " " + call(new Cell("s")));
		Sys.println(pass(new Horn()));
		Sys.println(best([new Card(2), new Card(9), new Card(4)]).value);
		var register = new Register(child);
		Sys.println(register.mark(2));
		Sys.println(register.text());
		Sys.println(register.base() == child);
		Sys.println(child.hits + " " + child.name);
		Sys.println(new Register(new Base("b")).text());
		Sys.println(label(child) + " " + label({name: "record"}));
		Sys.println(outer(child));
		each([child], ping -> Sys.println(ping.ping()));
	}
}
