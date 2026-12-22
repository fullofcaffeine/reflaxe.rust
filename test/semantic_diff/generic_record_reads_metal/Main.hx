typedef Box<T> = {value:T};
typedef Maybe<T> = {?value:T};
typedef Pair<A, B> = {first:A, second:B, all:Array<A>};

enum Color {
	Red;
	Mix(amount:Int);
}

class Animal {
	public var name:String;

	public function new(name:String)
		this.name = name;
}

class Cat extends Animal {}

/** The record is the only field that mentions `T`. **/
class Holder<T> {
	public var box:Box<T>;

	public function new(box:Box<T>)
		this.box = box;

	public function get():T
		return box.value;

	public function replace(value:T):T {
		var old = box.value;
		box.value = value;
		return old;
	}
}

/** `A` is stored directly, `B` only inside a record. **/
class Both<A, B> {
	public var plain:A;
	public var box:Box<B>;

	public function new(plain:A, box:Box<B>) {
		this.plain = plain;
		this.box = box;
	}
}

/** Generic code that reads records with a field of type `T` (haxe_rust-f94f). **/
class Main {
	static function open<T>(box:Box<T>):T
		return box.value;

	static function openTwice<T>(box:Box<T>):Array<T>
		return [open(box), box.value];

	static function orElse<T>(box:Maybe<T>, fallback:T):T
		return box.value == null ? fallback : box.value;

	static function nullable<T>(box:{value:Null<T>}):Null<T>
		return box.value;

	static function swap<A, B>(pair:Pair<A, B>):Pair<B, A>
		return {first: pair.second, second: pair.first, all: [pair.second]};

	static function count<A, B>(pair:Pair<A, B>):Int
		return pair.all.length;

	static function apply<T>(record:{f:T->T}, value:T):T
		return record.f(value);

	static function put<T>(box:Box<T>, value:T):Void
		box.value = value;

	static function main():Void {
		Sys.println(open({value: 1}) + 1);
		Sys.println(open({value: 1.5}));
		Sys.println(open({value: "text"}) + "!");
		Sys.println(open({value: true}));
		Sys.println(open({value: Mix(2)}));
		Sys.println(open({value: [1, 2, 3]}).length);
		Sys.println(open({value: {value: 7}}).value);
		Sys.println(open({value: n -> n * 2})(21));
		var animal:Animal = new Cat("cat");
		var animals:Box<Animal> = {value: animal};
		open(animals).name += "s";
		Sys.println(animal.name);
		Sys.println(openTwice(animals).length);

		var missingInt:Null<Int> = null;
		var missingText:Null<String> = null;
		var missingAnimal:Null<Animal> = null;
		var emptyInt:Box<Null<Int>> = {value: missingInt};
		var emptyText:Box<Null<String>> = {value: missingText};
		var emptyAnimal:Box<Null<Animal>> = {value: missingAnimal};
		Sys.println(open(emptyInt) == null);
		Sys.println(open(emptyText) == null);
		Sys.println(open(emptyAnimal) == null);
		put(emptyInt, 5);
		put(emptyText, "set");
		put(emptyAnimal, animal);
		Sys.println(open(emptyInt));
		Sys.println(open(emptyText));
		Sys.println(open(emptyAnimal).name);

		var none:Maybe<Int> = {};
		var noText:Maybe<String> = {};
		Sys.println(orElse(none, 3));
		Sys.println(orElse(noText, "fallback"));
		none.value = 4;
		noText.value = "given";
		Sys.println(orElse(none, 3));
		Sys.println(orElse(noText, "fallback"));
		Sys.println(nullable({value: missingInt}) == null);
		Sys.println(nullable({value: Red}));

		var pair:Pair<Int, String> = {first: 1, second: "two", all: [1, 2]};
		var swapped = swap(pair);
		Sys.println(swapped.first + swapped.second);
		Sys.println(count(pair) + count(swapped));
		Sys.println(apply({f: (n:Int) -> n + 1}, 1));

		var holder = new Holder({value: "old"});
		Sys.println(holder.get());
		Sys.println(holder.replace("new"));
		Sys.println(holder.box.value);
		var numbers = new Holder<Null<Int>>({value: missingInt});
		Sys.println(numbers.replace(9) == null);
		Sys.println(numbers.get());
		var both = new Both(1, {value: "b"});
		Sys.println(both.plain + both.box.value);
	}
}
