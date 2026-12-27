class Store<T> {
	public static var total = 0;
	final items:Array<T> = [];
	final listeners:Array<Int->Void> = [];
	public function new() listeners.push(count);
	static function count(n:Int):Void total += n;
	public static function twice(n:Int):Void total += n * 2;
	public function add(item:T):Void {
		items.push(item);
		for (listener in listeners) listener(items.length);
	}
	public function quiet():Bool return listeners.remove(count);
}
class Main {
	static function main() {
		var texts = new Store<String>();
		texts.add("a");
		Sys.println(texts.quiet() + " " + texts.quiet());
		texts.add("b");
		var numbers = new Store<Int>();
		numbers.add(1);
		Sys.println(numbers.quiet() + " " + Store.total);
		var listener = Store.twice;
		var all:Array<Int->Void> = [listener];
		Sys.println((listener == Store.twice) + " " + all.indexOf(Store.twice));
		all[0](5);
		Sys.println(Store.total);
	}
}
