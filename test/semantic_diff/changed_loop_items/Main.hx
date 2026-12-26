using Lambda;
class Main {
	static function first(words:Array<String>):Array<String> { var out = []; for (word in words) { while (word.length > 1) word = word.substr(0, word.length - 1); out.push(word); } return out; }
	static function main() {
		var words = ["ab", "cd"];
		Sys.println(first(words).join(",") + " " + words.join(","));
		var numbers = [1, 2]; var steps = [];
		for (number in numbers) { steps.push(() -> number++); steps.push(() -> number); }
		for (step in steps) Sys.println(step());
		steps = [];
		for (index => number in numbers) { steps.push(() -> { index += 10; number += index; }); }
		for (step in steps) Sys.println(step());
		for (index => number in numbers) { index *= 2; number -= index; Sys.println(index + ":" + number); }
		var map = ["a" => 1];
		for (value in map) { value += 2; Sys.println(value); }
		for (key in map.keys()) { key += "!"; Sys.println(key); }
		for (key => value in map) { key += "?"; value = -value; Sys.println(key + value); }
		var list = new List<Int>(); list.add(4);
		for (item in list) { item = item * item; Sys.println(item); }
		var held:Array<Null<Int>> = [null, 3]; for (h in held) { if (h == null) h = 0; Sys.println(h + 1); }
		for (part in "x-y".split("-")) { part = part + part; Sys.println(part); }
		for (grid in [[1], [2]].copy()) { grid = grid.concat([9]); Sys.println(grid); }
		var records = [{n: 1}]; for (record in records) { record.n++; record = {n: 9}; Sys.println(record.n); } Sys.println(records[0].n);
	}
}
