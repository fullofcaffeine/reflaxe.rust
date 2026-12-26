class Box<V> {
	var held:V;
	public var reads = 0;
	public function new(held:V) this.held = held;
	public function get():V { reads++; return held; }
	public function put(value:V):V { var old = held; held = value; return old; }
}
class Pair<A, B> extends Box<A> {
	final other:B;
	public function new(a:A, b:B) { super(a); other = b; }
	public function second():B return other;
}
class Main {
	static function next<T:{function get():Int;}>(item:T):Int return item.get() + 1;
	static function text<T:{function get():String;}>(item:T):String return item.get() + "!";
	static function swap<T:{var reads:Int; function put(value:Int):Int;}>(item:T, value:Int):String return item.put(value) + "/" + item.reads;
	static function second<T:{function second():String;}>(item:T):String return item.second();
	static function reads<T:{var reads:Int;}>(item:T):Int return item.reads;
	static function main() {
		var box = new Box(3);
		Sys.println(next(box) + " " + swap(box, 8) + " " + next(box) + " " + reads(box));
		var word = new Box("w");
		Sys.println(text(word) + " " + reads(word));
		var pair = new Pair(5, "five");
		Sys.println(next(pair) + " " + second(pair) + " " + reads(pair));
		Sys.println([new Box(1), new Box(2)].map(b -> next(b)).join(","));
	}
}
