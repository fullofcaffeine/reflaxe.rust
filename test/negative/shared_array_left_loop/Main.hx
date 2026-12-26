/** The `break` leaves the loop with `keep` and `items` as one array, although the loop body ends in a `return`. **/
class Main {
	static var keep:Array<Int>;

	static function leave(stops:Bool):Int {
		var items:Array<Null<Int>> = [1, 2];
		while (true) {
			keep = items;
			if (stops)
				break;
			return 0;
		}
		items.push(3);
		return keep.length;
	}

	static function main() {
		Sys.println(leave(true));
	}
}
