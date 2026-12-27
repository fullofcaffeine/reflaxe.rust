/** A second loop over the same iterator goes on where the first one stopped. **/
class Reader {
	final lines:Iterator<String>;

	public function new(lines:Iterator<String>)
		this.lines = lines;

	public function header():Int {
		var count = 0;
		for (line in lines) {
			if (line == "")
				break;
			count++;
		}
		return count;
	}

	public function body():String {
		var text = "";
		for (line in lines)
			text += line + ";";
		return text;
	}
}

class Main {
	static function sum(numbers:Iterator<Int>):Int {
		var total = 0;
		for (n in numbers)
			total += n;
		return total;
	}

	static function main() {
		var numbers = [1, 2, 3, 4, 5, 6];
		var each = numbers.iterator();
		for (n in each)
			if (n == 2)
				break;
		var rest = "";
		for (n in each)
			rest += n;
		Sys.println(rest + " " + each.hasNext());

		var shared = numbers.iterator();
		for (_ in 0...2)
			for (n in shared)
				if (n % 3 == 0)
					break;
		Sys.println(shared.hasNext() + " " + sum(shared));

		var twice = numbers.iterator();
		twice.next();
		Sys.println(sum(twice) + " " + sum(twice));

		var keys = ["a" => 1].keys();
		for (key in keys)
			Sys.println(key);
		for (key in keys)
			Sys.println("again " + key);

		var pairs = ["x", "y", "z"].keyValueIterator();
		for (index => text in pairs)
			if (index == 0)
				break;
		for (index => text in pairs)
			Sys.println(index + text);

		var reader = new Reader(["from", "to", "", "hello", "bye"].iterator());
		Sys.println(reader.header() + " " + reader.body());
	}
}
