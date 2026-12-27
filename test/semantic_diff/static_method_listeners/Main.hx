typedef Listener = Int->Void;
class Signal<T> {
	final slots:Array<T> = [];
	public function new() {}
	public function add(slot:T):Void slots.push(slot);
	public function remove(slot:T):Bool return slots.remove(slot);
	public function has(slot:T):Bool return slots.indexOf(slot) >= 0;
	public function each(f:T->Void):Void for (slot in slots) f(slot);
	public function count():Int return slots.length;
}
class Log {
	public static var lines:Array<String> = [];
	public static function first(n:Int):Void lines.push("first " + n);
	public static function second(n:Int):Void lines.push("second " + n);
	public static function identity<T>(value:T):T return value;
	public static function listen(to:Signal<Listener>):Void to.add(first);
	public static function ignore(from:Signal<Listener>):Bool return from.remove(first);
}
class Main {
	static function plus(a:Int, b:Int):Int return a + b;
	static function minus(a:Int, b:Int):Int return a - b;
	static function onTick(n:Int):Void Sys.println("tick " + n);
	static function pick(add:Bool):Int->Int->Int return add ? plus : minus;
	static function main() {
		var signal = new Signal<Listener>();
		signal.add(onTick);
		signal.add(Log.second);
		Log.listen(signal);
		Sys.println(signal.has(onTick) + " " + signal.has(Log.first) + " " + signal.count());
		signal.each(slot -> slot(1));
		Sys.println(signal.remove(onTick) + " " + signal.remove(onTick) + " " + Log.ignore(signal) + " " + signal.count());
		signal.each(slot -> slot(2));
		Sys.println(Log.lines.join(","));
		var list = new List<Int->Int->Int>();
		list.add(plus);
		Sys.println(list.remove(minus) + " " + list.remove(plus) + " " + list.length);
		var chosen = pick(true);
		Sys.println((chosen == plus) + " " + (chosen == minus) + " " + (chosen != plus) + " " + (plus == chosen) + " " + chosen(4, 3));
		chosen = minus;
		Sys.println((chosen == minus) + " " + (pick(false) == chosen));
		var record = {run: plus};
		Sys.println((record.run == plus) + " " + record.run(1, 2));
		var same = Log.identity(plus);
		Sys.println(same == plus);
	}
}
