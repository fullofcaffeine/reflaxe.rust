class Holder {
	public var size:() -> Int = () -> 3;

	public function new() {}
}

/** The record reads the function that the object holds, so it needs the same type in Rust. **/
class Main {
	static function half<T:{function size():Float;}>(item:T):Float
		return item.size() / 2;

	static function main() {
		var holder = new Holder();
		#if !constraint
		var record:{function size():Float;} = holder;
		Sys.println(record.size());
		#else
		Sys.println(half(holder));
		#end
	}
}
