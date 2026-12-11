@:generic
class Pair<T> {
	final first:T;
	final second:T;

	public function new(first:T, second:T) {
		this.first = first;
		this.second = second;
	}

	public function text():String {
		return "(" + 1 + "," + 2 + ")";
	}
}
