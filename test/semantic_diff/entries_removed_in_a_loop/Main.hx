/** A loop over a map reads each value when it gets there, so an entry that the loop removed is null. **/
class Key {
	public final number:Int;

	public function new(number:Int)
		this.number = number;
}

class Main {
	static function main() {
		var map = new Map<Key, String>();
		var keys = [for (i in 0...3) new Key(i)];
		for (key in keys)
			map[key] = "v" + key.number;
		var texts = 0, nulls = 0;
		for (key => value in map) {
			if (value == null)
				nulls++;
			else
				texts++;
			for (other in keys)
				if (other != key)
					map.remove(other);
		}
		Sys.println(texts + " " + nulls);

		var counts = new Map<Key, Int>();
		for (key in keys)
			counts[key] = key.number + 1;
		var sum = 0;
		for (_ => count in counts)
			sum += count;
		Sys.println(sum);
		Sys.println([for (key => _ in counts.copy()) key.number].length);

		// An `Int` has no null, so a loop reads a value that can be missing as `Null<Int>`.
		var missing = 0;
		for (key in counts.keys()) {
			var count:Null<Int> = counts[key];
			if (count == null)
				missing++;
			for (other in keys)
				if (other != key)
					counts.remove(other);
		}
		Sys.println(missing);
	}
}
