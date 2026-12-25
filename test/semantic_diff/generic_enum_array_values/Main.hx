enum Group<T> {
	Two(first:T, second:T);
	Many(items:Array<T>);
	Deep(rows:Array<Array<T>>, extra:Null<T>);
}

enum Either<L, R> {
	Left(value:L);
	Right(value:R);
}

class Holder<T> {
	var group:Group<T>;

	public function new(group:Group<T>)
		this.group = group;

	public function parts():Array<Any>
		return Type.enumParameters(group);

	public function text():String
		return "" + group;
}

/** Its inherited methods work on a `Group<Array<T>>`. **/
class RowHolder<T> extends Holder<Array<T>> {
	public function count():Int
		return parts().length;
}

class WordHolder extends Holder<String> {}

class Bag<T> {
	var items:Array<T>;

	public function new(items:Array<T>)
		this.items = items;

	public function keyValueIterator()
		return items.keyValueIterator();
}

/** `Type.enumParameters` of a generic enum whose cases hold arrays of the type parameter. **/
class Main {
	static function describe<T>(group:Group<T>):String {
		var parts = Type.enumParameters(group);
		return parts.length + ":" + parts.join("|");
	}

	static function pairOf<T>(item:T):String
		return "" + Two([item], [item, item]);

	static function main() {
		Sys.println(describe(Two(1, 2)));
		Sys.println(describe(Many(["x", "y"])));
		Sys.println(describe(Deep([[1.5], [2.5, 3.5]], null)));
		var rows = new RowHolder(Two([1], [2, 3]));
		Sys.println(rows.count() + " " + rows.parts() + " " + rows.text());
		var words = new WordHolder(Many(["a", "b"]));
		Sys.println(words.parts() + " " + words.text());
		Sys.println(pairOf("p") + " " + pairOf(4));
		// Nothing names the other type argument of these two.
		Sys.println(Type.enumParameters(Left(1)) + " " + Type.enumParameters(Right("r")));
		for (index => item in new Bag(["k", "v"]))
			Sys.println(index + "=" + item);
	}
}
