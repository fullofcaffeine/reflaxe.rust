import rust.Borrow;
import sys.thread.Thread;

/** A constructor is scanned like any method: its spawned job captures a borrow-only value. **/
class Worker {
	public function new() {
		var values = [1, 2, 3];
		Borrow.withRef(values, borrowed -> {
			Thread.create(() -> {
				var keep = borrowed;
				Sys.println(Std.string(keep));
			});
		});
	}
}

class Main {
	static function main():Void {
		new Worker();
	}
}
