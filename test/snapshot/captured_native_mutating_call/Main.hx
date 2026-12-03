import rust.Vec;

/**
	A native `&mut self` method (`@:rustMutating`) called on a local that a closure captures and
	reassigns must change the shared cell, not a copy (haxe_rust-1yo9).
**/
class Main {
	static function main() {
		var values = new Vec<Int>();
		function reset():Void {
			values = new Vec<Int>();
		}
		reset();
		values.push(1);
		values.push(values.isEmpty() ? 0 : 2);
		var popped = values.pop();
		values.push(10);
		var count = 0;
		for (_ in values)
			count++;
		Sys.println(count + " " + switch (popped) {
			case Some(v): Std.string(v);
			case None: "none";
		});
		var total = 0;
		for (v in values)
			total += v;
		Sys.println(total);
	}
}
