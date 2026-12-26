/** Generic classes that store functions which take or return their type parameter. **/
class Signal<T> {
	final listeners = new Map<String, Array<T->Void>>();

	/** Every listener that was ever added. **/
	public final all = new Log<T->Void>();

	public function new() {}

	public function on(name:String, listener:T->Void):() -> Bool {
		var known = listeners.get(name);
		if (known == null)
			listeners.set(name, known = []);
		known.push(listener);
		all.add(listener);
		return () -> known.remove(listener);
	}

	public function emit(name:String, value:T):Int {
		var known = listeners.get(name);
		if (known == null)
			return 0;
		for (listener in known.copy())
			listener(value);
		return known.length;
	}
}

class Registry<K, V> {
	final makers = new Map<Int, K->V>();
	final checks = new Map<String, (K, V) -> Bool>();

	public function new() {}

	public function maker(id:Int, make:K->V):Registry<K, V> {
		makers.set(id, make);
		return this;
	}

	public function check(name:String, accept:(K, V) -> Bool):Registry<K, V> {
		checks.set(name, accept);
		return this;
	}

	public function make(id:Int, key:K):Null<V> {
		var make = makers.get(id);
		if (make == null)
			return null;
		var value = make(key);
		for (name => accept in checks)
			if (!accept(key, value))
				throw "refused by " + name;
		return value;
	}
}

/** Its text needs a conversion for every element type of an array, also for functions. **/
class Log<T> {
	final items:Array<T> = [];

	public function new() {}

	public function add(item:T):Log<T> {
		items.push(item);
		return this;
	}

	public function size():Int
		return items.length;

	public function last():T
		return items[items.length - 1];

	public function toString():String
		return "log " + items;
}

class Main {
	static function main() {
		Sys.println(new Log<Array<Int>>().add([1, 2]).add([3]).toString());
		var signal = new Signal<{x:Int}>();
		var seen = [];
		var off = signal.on("a", event -> seen.push(event.x));
		signal.on("a", event -> {
			event.x++;
			seen.push(event.x * 10);
		});
		Sys.println(signal.emit("a", {x: 1}) + " " + signal.emit("b", {x: 2}));
		Sys.println(off());
		signal.emit("a", {x: 5});
		Sys.println(seen.join(" ") + " " + signal.all.size());
		signal.all.last()({x: 7});
		Sys.println(seen.join(" "));
		var halves = new Log<Float->Void>().add(number -> Sys.println("half " + number / 2));
		halves.last()(3);

		var texts = new Signal<String>();
		texts.on("t", text -> Sys.println("text " + text));
		Sys.println(texts.emit("t", "hello"));

		var registry = new Registry<Int, String>().maker(1, number -> "n" + number).check("short", (number, text) -> text.length < 4);
		Sys.println(registry.make(1, 42));
		Sys.println(registry.make(2, 42) == null);
		try {
			registry.make(1, 12345);
		} catch (error:String) {
			Sys.println(error);
		}

		// The same number of parameters as above, with fixed types.
		var plain = new Map<String, Int->Void>();
		plain.set("show", number -> Sys.println("plain " + number));
		plain.get("show")(3);
		var steps:Array<Int->Int> = [number -> number + 1, number -> number * 2];
		var value = 5;
		for (step in steps)
			value = step(value);
		Sys.println(value);

		// Untyped code finds the parameter types of these functions, although generic code stores such functions too.
		var mixed:Array<Dynamic> = [(number:Float) -> number / 2, (text:String) -> text + "!", steps[1]]; // dynamic-usage-guard: allow the case needs untyped functions
		Sys.println(mixed[0](5) + " " + mixed[1]("hey") + " " + mixed[2](21));
		var untypedLog = new Log<Dynamic>().add(halves.last()); // dynamic-usage-guard: allow the case needs untyped functions
		untypedLog.last()(5);
		var held = new Map<String, Dynamic>(); // dynamic-usage-guard: allow the case needs untyped functions
		held.set("steps", steps);
		Sys.println(held.get("steps")[0](6));
		var quarters = new Map<String, Array<Float->Float>>();
		quarters.set("h", [number -> number / 4]);
		var untyped_:Dynamic = quarters.get("h"); // dynamic-usage-guard: allow the case needs untyped functions
		Sys.println(untyped_[0](2));
	}
}
