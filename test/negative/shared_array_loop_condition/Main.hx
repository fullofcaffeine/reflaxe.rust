/** The condition hands the array on once more when the loop ends, although the loop body always returns. **/
class Main {
	static var keep:Array<Int> = [];

	static function leave(least:Int):Int {
		var items:Array<Null<Int>> = [1, 2];
		while ((keep = items).length > least)
			return 0;
		items.push(3);
		return keep.length;
	}

	static function main() {
		Sys.println(leave(2));
	}
}
