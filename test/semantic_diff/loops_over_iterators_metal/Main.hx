using Lambda;

/** Loops over the iterator of an array, also as the only statement of a branch and with a body that uses the iterator. **/
class Shelf {
	public final books:Array<String>;

	public function new(books:Array<String>)
		this.books = books;

	public function longest():Null<String>
		return books.fold((book, best) -> best == null || book.length > best.length ? book : best, null);

	public function lengths():Array<Int>
		return books.map(book -> book.length).filter(length -> length > 0);

	public function has(title:String):Bool
		return books.has(title) || books.exists(book -> book == title + "!");

	public function short():Int
		return books.count(book -> book.length < 2);

	public function titles(loud:Bool):String {
		var out = "";
		if (loud)
			for (book in books.iterator())
				out += book.toUpperCase();
		else
			for (book in books)
				out += book;
		return out;
	}
}

class Main {
	static function joined(words:Array<String>, wanted:Bool):String {
		var out = "";
		if (wanted) {
			var each = words.iterator();
			while (each.hasNext()) {
				var word = each.next();
				out += word;
				if (each.hasNext())
					out += ", ";
			}
		}
		{
			var each = words.iterator();
			while (each.hasNext()) {
				var word = each.next();
				if (word == "b" && each.hasNext())
					out += " then " + each.next();
			}
		}
		return out;
	}

	static function pairs(numbers:Array<Int>):Int {
		var count = 0;
		{
			var each = numbers.iterator();
			while (each.hasNext()) {
				each.next();
				if (each.hasNext())
					each.next();
				count++;
			}
		}
		return count;
	}

	static function countAll<T>(items:Iterable<T>):Int {
		var count = 0;
		for (_ in items)
			count++;
		return count;
	}

	static function firstOf(each:Iterator<String>):String
		return each.hasNext() ? each.next() : "none";

	static inline function separated<T>(items:Iterable<T>):String {
		var out = "";
		var each = items.iterator();
		while (each.hasNext()) {
			out += each.next();
			if (each.hasNext())
				out += "|";
		}
		return out;
	}

	static function main() {
		var numbers = [1, 2, 3, 4, 5];
		Sys.println(numbers.count() + " " + numbers.count(n -> n > 2) + " " + numbers.fold((n, sum) -> n + sum, 0));
		Sys.println(numbers.exists(n -> n == 3) + " " + numbers.has(9) + " " + numbers.foreach(n -> n > 0) + " " + numbers.find(n -> n > 3));
		Sys.println(joined(["a", "b", "c", "d"], true));
		Sys.println(pairs(numbers) + " " + countAll(numbers) + " " + countAll(new List<Int>()));

		var shelf = new Shelf(["x", "y"]);
		Sys.println(shelf.titles(true) + shelf.titles(false) + shelf.short() + shelf.books.count());

		Sys.println(shelf.longest() + " " + shelf.lengths() + " " + shelf.has("y") + " " + shelf.has("w"));
		Sys.println(Lambda.array(shelf.books).length + " " + Lambda.empty(shelf.books) + " " + Lambda.indexOf(shelf.books, "y"));
		// Whole numbers read as an `Iterable<Float>`.
		var halves:Iterable<Float> = numbers;
		var half = 0.0;
		for (n in halves)
			half += n / 2;
		Sys.println(half);

		// The iterator of an `Iterable` variable, used without a loop of its own.
		var held:Iterable<String> = shelf.books;
		var each = held.iterator();
		var first = each.next();
		for (rest in each)
			first += "-" + rest;
		Sys.println(first + " " + firstOf(held.iterator()) + " " + separated(shelf.books) + " " + separated(numbers));
		var known = [1.5, 2.5];
		var perhaps:Iterable<Null<Float>> = known;
		var values = perhaps.iterator();
		var total = 0.0;
		while (values.hasNext()) {
			var value = values.next();
			total += value == null ? 100 : value;
		}
		Sys.println(total);
		var steps = 0;
		while (held.iterator().hasNext() && steps < 2)
			steps++;
		Sys.println(steps);
		if (steps == 2) {
			var i = 0;
			while (i < 3)
				i++;
			steps = i;
		}
		Sys.println(steps);

		// The iterator reads the array at each step.
		var grown = "";
		for (n in numbers.iterator()) {
			if (n == 2)
				numbers[2] = 30;
			if (n == 5)
				numbers.push(6);
			grown += n + " ";
		}
		Sys.println(grown);

		// Another array in the variable does not change the loop.
		var words = ["p", "q"];
		var seen = "";
		for (word in words.iterator()) {
			words = ["changed"];
			seen += word;
		}
		Sys.println(seen + " " + words);

		var gaps:Array<Null<Int>> = [1, null, 3];
		var nulls = 0;
		if (gaps.length == 3)
			for (gap in gaps.iterator())
				if (gap == null)
					nulls++;
		Sys.println(nulls + " " + gaps.count(gap -> gap != null));

		var nested = [[1], [2, 3]], total = 0;
		for (row in nested.iterator())
			for (cell in row.iterator())
				total += cell;
		Sys.println(total + " " + nested.flatten().length);
	}
}
