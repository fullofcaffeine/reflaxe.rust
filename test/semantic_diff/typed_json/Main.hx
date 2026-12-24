import haxe.Json;

typedef Item = {
	n:Int,
	f:Float,
	s:String,
	?o:Int,
	?tags:Array<String>,
	?list:Array<{v:Int, w:Array<Float>}>,
	?sub:{k:Bool, ?names:Array<String>}
}

typedef Node = {name:String, ?children:Array<Node>}

/** JSON text read with a declared type, the usual way to read JSON in Haxe. **/
class Main {
	static function load(text:String):Item
		return Json.parse(text);

	static function total(node:Node):Int {
		var sum = 1;
		if (node.children != null)
			for (child in node.children)
				sum += total(child);
		return sum;
	}

	static function records() {
		var item = load('{"n":1,"f":2,"s":"text","o":4,"tags":["a","b"],"list":[{"v":7,"w":[1,2.5]},{"v":8,"w":[]}],"sub":{"k":true,"names":["x"]}}');
		Sys.println(item.n + " " + item.f + " " + item.s + " " + item.o);
		Sys.println(item.tags.join("+") + " " + item.tags.length);
		for (entry in item.list)
			Sys.println(entry.v + ":" + entry.w.length);
		Sys.println(item.list[0].w[0] + item.list[0].w[1]);
		Sys.println(item.sub.k + " " + item.sub.names[0]);
		item.tags.push("c");
		item.n++;
		var same:Item = item;
		Sys.println(same.tags.join("+") + " " + same.n);
		Sys.println(Json.parse(Json.stringify(item)).tags.length);

		var short = load('{"n":3,"f":1.5,"s":null,"sub":null}');
		Sys.println(short.s == null);
		Sys.println(short.o == null);
		Sys.println(short.tags == null);
		Sys.println(short.sub == null);
	}

	static function arrays() {
		var numbers:Array<Int> = Json.parse("[3,1,2]");
		numbers.sort((a, b) -> a - b);
		Sys.println(numbers.join(","));
		var floats:Array<Float> = Json.parse("[1,2.5]");
		Sys.println(floats[0] + floats[1]);
		var rows:Array<Array<String>> = Json.parse('[["a","b"],[],["c"]]');
		Sys.println(rows.length + " " + rows[0][1] + " " + rows[2][0]);
		var items:Array<Item> = Json.parse('[{"n":1,"f":1,"s":"x"},{"n":2,"f":2,"s":"y","tags":["t"]}]');
		Sys.println(items.map(i -> i.s).join("/") + " " + items[1].tags[0]);
		var gaps:Array<Null<Int>> = Json.parse("[1,null,3]");
		Sys.println(gaps[1] == null);
	}

	static function untyped_values() {
		var data:Dynamic = Json.parse('{"rows":[{"n":1},"text",[1,2]],"name":"d"}'); // dynamic-usage-guard: allow untyped JSON is the subject of this test
		Sys.println(data.rows.length);
		Sys.println(data.rows[0].n);
		data.rows[0].n = 5;
		Sys.println(data.rows[0].n);
		Sys.println(data.rows[1].length + " " + data.rows[2].length);
		var name:String = data.name;
		Sys.println(name);
		var first:{n:Int} = data.rows[0];
		first.n = 6;
		Sys.println(data.rows[0].n);
		var tagged:Dynamic = Json.parse('{"tags":["a"]}'); // dynamic-usage-guard: allow untyped JSON is the subject of this test
		var typed:{tags:Array<String>} = tagged;
		typed.tags.push("b");
		Sys.println(tagged.tags.length);
		var again:{tags:Array<String>} = tagged;
		Sys.println(again.tags == typed.tags);
	}

	/** A record may be read as several types, and code that holds the record keeps reading it. **/
	static function severalTypes() {
		var data:Dynamic = Json.parse('{"n":1.0,"rows":[{"n":1,"tags":["a"]}],"names":["x"]}'); // dynamic-usage-guard: allow untyped JSON is the subject of this test
		var plain:{n:Int, rows:Array<{n:Int}>} = data;
		Sys.println(plain.n + " " + plain.rows[0].n);
		var tagged:{rows:Array<{tags:Array<String>}>, names:Array<String>} = data;
		tagged.rows[0].tags.push("b");
		plain.rows.push({n: 5});
		Sys.println(tagged.rows[0].tags.length + " " + data.rows.length + " " + tagged.names[0]);
		var made:{list:Array<Dynamic>} = {list: ["a"]}; // dynamic-usage-guard: allow a record whose own type is untyped must stay readable
		var untyped_made:Dynamic = made; // dynamic-usage-guard: allow a record whose own type is untyped must stay readable
		var other:{list:Array<String>} = untyped_made;
		Sys.println(made.list.length + " " + (other == made));
		var loose:Item = Json.parse('{"n":1,"f":1,"s":"x","tags":"oops"}');
		Sys.println(loose.n);
		var held:Dynamic = Json.parse('{"n":1,"f":1,"s":"x","tags":["a"]}'); // dynamic-usage-guard: allow untyped JSON is the subject of this test
		var raw:Array<Dynamic> = held.tags; // dynamic-usage-guard: allow untyped JSON is the subject of this test
		var typed:Item = held;
		raw.push("b");
		Sys.println(raw.length + " " + typed.s);
	}

	static function main() {
		records();
		severalTypes();
		arrays();
		untyped_values();
		var tree:Node = Json.parse('{"name":"a","children":[{"name":"b","children":[{"name":"c"}]},{"name":"d"}]}');
		Sys.println(total(tree) + " " + tree.children[0].children[0].name);
		Sys.println(haxe.crypto.Sha224.make(haxe.io.Bytes.ofString("abc")).toHex());
	}
}
