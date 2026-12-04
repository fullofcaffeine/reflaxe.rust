/** Uses the program's `Vec` before the extern `rust.Vec`. **/
class Main {
	static function mine(v:Vec<Int>):Int {
		return v.first;
	}

	static function native(v:rust.Vec<Int>):Int {
		v.push(2);
		var total = 0;
		for (value in v)
			total += value;
		return total;
	}

	static function main():Void {
		var own = new Vec<Int>(7);
		Sys.println(mine(own));
		var values = new rust.Vec<Int>();
		values.push(1);
		Sys.println(native(values));
	}
}
