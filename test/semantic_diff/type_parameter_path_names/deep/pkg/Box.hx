package deep.pkg;

/** A generic class in a two-segment package; its parameter prints as `deep.pkg.Box.T`. **/
class Box<T> {
	public final value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function map<R>(transform:T->R):Box<R> {
		return new Box(transform(value));
	}
}

/** A class in the same package with a parameter named like the box's parameter. **/
class T {
	public final count:Int;

	public function new(count:Int) {
		this.count = count;
	}
}

private class Hidden {
	public final secret:Int;

	public function new(secret:Int) {
		this.secret = secret;
	}
}

class Reveal {
	public static function hidden(value:Int):Int {
		return new Hidden(value).secret;
	}
}
