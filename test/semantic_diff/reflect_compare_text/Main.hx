// `Reflect.compare` of texts: order, equality and null, as a sort key and with effects in the arguments.
class Main {
	static var calls = 0;

	static function next(text:Null<String>):Null<String> {
		calls++;
		return text;
	}

	static function main() {
		var none:Null<String> = null;
		Sys.println(Reflect.compare("a", "b") + " " + Reflect.compare("b", "a") + " " + Reflect.compare("a", "a"));
		Sys.println(Reflect.compare("a", none) + " " + Reflect.compare(none, "a") + " " + Reflect.compare(none, none));
		Sys.println(Reflect.compare(next("x"), next("w")) + " " + calls);
		var names = ["pear", "fig", "Fig", "apple", "", "fig"];
		names.sort(Reflect.compare);
		Sys.println(names);
		var records = [{name: "z", n: 1}, {name: "a", n: 2}, {name: "m", n: 3}];
		records.sort((x, y) -> Reflect.compare(x.name, y.name));
		Sys.println([for (r in records) r.name + r.n]);
		records.sort((x, y) -> Reflect.compare(y.name.toUpperCase(), x.name.toUpperCase()));
		Sys.println([for (r in records) r.name]);
		Sys.println(records[0].name);
	}
}
