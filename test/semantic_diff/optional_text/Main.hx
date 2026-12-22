class Holder {
	public var name:Null<String>;

	public function new(?name:String) {
		this.name = name;
	}
}

/** Text that may be null: joined, appended to and asked for its members (haxe_rust-u1vg). **/
class Main {
	static var shared:Null<String> = null;

	static function find(key:String):Null<String> {
		return key == "x" ? "ex" : null;
	}

	static function size(value:Null<String>):Int {
		return value == null ? 0 : value.length;
	}

	static function withDefault(value:String, ?prefix:String = "d"):String {
		return prefix + value;
	}

	static function joins():Void {
		var present:Null<String> = "m";
		var missing:Null<String> = null;
		Sys.println("a " + present + " " + missing);
		Sys.println(present + missing);
		Sys.println(find("x") + " " + find("y"));
		var record:{?name:String} = {};
		record.name = "hi";
		var empty:{?name:String} = {};
		Sys.println("x" + record.name + empty.name);
		var map = ["a" => "x"];
		Sys.println(map["a"] + "y" + map["b"]);
		var list:Array<Null<String>> = ["l", null];
		Sys.println("list " + list[0] + list[1]);
		Sys.println(new Holder("held").name + new Holder().name);
		Sys.println(withDefault("v") + withDefault("v", "p"));
		Sys.println('$present-$missing');
		Sys.println(Std.string(missing) + Std.string(present));
		Sys.println(present);
	}

	static function appends():Void {
		var text = "t";
		var present:Null<String> = "p";
		var missing:Null<String> = null;
		text += present;
		text += missing;
		Sys.println(text);
		present += "q";
		missing += "r";
		Sys.println(present);
		Sys.println(missing);
		var holder = new Holder("h");
		holder.name += present;
		holder.name += 1;
		Sys.println(holder.name);
		shared += "s";
		shared += present;
		Sys.println(shared);
		var record = {t: "r"};
		record.t += present;
		Sys.println(record.t);
		var list:Array<Null<String>> = ["l", null];
		list[0] += present;
		list[1] += "z";
		Sys.println(list.join(","));
		var later:Null<String> = "c";
		var add = function() later += "d";
		add();
		add();
		Sys.println(later);
	}

	static function members():Void {
		Sys.println(size("four") + size(null));
		var present:Null<String> = "Hello World";
		Sys.println(present.length);
		Sys.println(present.toUpperCase() + present.toLowerCase());
		Sys.println(present.substr(1, 3) + present.substring(2) + present.charAt(4));
		Sys.println(present.indexOf("o") + present.lastIndexOf("o"));
		Sys.println(present.charCodeAt(0));
		Sys.println(present.split(" ").join("|"));
		Sys.println(find("x").length);
		Sys.println(StringTools.replace(present, "World", "there"));
		Sys.println(StringTools.startsWith(present, "He"));
		Sys.println(present.length);
		Sys.println(present < "Z");
		Sys.println("Z" <= present);
		Sys.println(present == "Hello World");
	}

	/** Text created on the way and results that are used as values. **/
	static function results():Void {
		var present:Null<String> = "p";
		var map = ["k" => "v"];
		map["k"] += "w";
		map["new"] += "x";
		Sys.println(map["k"] + map["new"]);
		var after = present += "!";
		Sys.println(after + present);
		var plain = "s";
		var both = plain += present;
		Sys.println(both + plain);
		var holder = new Holder("h");
		Sys.println(holder.name += "2");
		var upper:Null<String> = find("x").toUpperCase();
		Sys.println(upper);
		var joined:Null<String> = present + "?";
		Sys.println(joined);
		var self:Null<String> = "ab";
		self += self;
		Sys.println(self);
		self += null;
		Sys.println(self);
		Sys.println(self += null);
		holder.name += null;
		Sys.println(holder.name += null);
		var optionalParts:Array<Null<String>> = ["o"];
		optionalParts[0] += null;
		Sys.println(optionalParts[0]);
		var count = 0;
		var add = () -> {
			present += null;
			count++;
		};
		add();
		Sys.println(present + count);
		var steps:Null<String> = null;
		for (i in 0...3)
			steps += (i == 1 ? null : "i" + i);
		Sys.println(steps);
		var parts:Array<String> = [];
		parts.push(present);
		Sys.println(parts.join(","));
		var failed = "none";
		try {
			Sys.println(find("y").length);
		} catch (e:haxe.Exception) {
			failed = "caught";
		}
		Sys.println(failed);
	}

	static function main():Void {
		joins();
		results();
		appends();
		members();
	}
}
