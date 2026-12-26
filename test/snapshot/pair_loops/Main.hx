/**
	The generated loops for `index => item` and `key => value`: they must take plain pairs, not a shared record
	for each step (haxe_rust-ytik, haxe_rust-82c4).
**/
class Main {
	static function sum(numbers:Array<Int>):Int {
		var sum = 0;
		for (index => number in numbers)
			sum += index * number;
		return sum;
	}

	static function lengths(names:Map<Int, String>, ages:Map<String, Int>):Int {
		var total = 0;
		for (key => name in names)
			total += key + name.length;
		for (name => age in ages)
			total += name.length + age;
		return total;
	}

	static function main() {
		Sys.println(sum([3, 4, 5]));
		Sys.println(lengths([1 => "one"], ["Ann" => 30]));
	}
}
