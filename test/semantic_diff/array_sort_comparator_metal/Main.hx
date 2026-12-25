// The comparator is ordinary code: it can read the array, contradict itself, or throw.
class Main {
	static function main() {
		var a = [3, 1, 2];
		a.sort((x, y) -> x - y + (a.length - a.length) * a[0]);
		Sys.println(a.join(","));

		var many = [for (i in 0...200) (i * 7919) % 211];
		var seed = 1;
		many.sort((x, y) -> {
			seed = (seed * 1103515 + 12345) & 0xffffff;
			return (seed >> 8) % 3 - 1;
		});
		var sum = 0;
		for (v in many) sum += v;
		Sys.println(many.length + " " + sum);
		many.sort((x, y) -> x - y);
		Sys.println(many.slice(0, 12).join(","));

		var kept = [2, 1];
		try kept.sort((x, y) -> throw "stop") catch (e:String) Sys.println(e + " " + kept.length);
		Sys.println(kept.length);
		var none:Array<Int> = [];
		none.sort((x, y) -> x - y);
		Sys.println(none.length);
	}
}
