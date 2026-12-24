/** Untyped code reads, changes and calls methods of arrays with any element type (haxe_rust-nzxk). **/
class Dog { public var name:String; public function new(n) name = n; public function toString() return "dog " + name; }
enum Kind { A; B(n:Int); }
class Main {
	static function main() {
		var rex = new Dog("rex");
		var dogs:Array<Dog> = [rex];
		var d:Dynamic = dogs; // dynamic-usage-guard: allow the test is about untyped values
		Sys.println(d.length);
		Sys.println(d[0]);
		Sys.println(d.push(new Dog("ada")));
		Sys.println(dogs.length + " " + dogs[1].name);
		d[0] = new Dog("bo");
		Sys.println(dogs[0].name);
		Sys.println(d.pop());
		Sys.println(d[5]);
		Sys.println(d.indexOf(dogs[0]) + " " + d.indexOf(rex));
		var lists:Array<Array<Int>> = [[1], [2, 3]];
		var l:Dynamic = lists; // dynamic-usage-guard: allow the test is about untyped values
		l[1].push(4);
		Sys.println(lists);
		Sys.println(l.map(function(x:Array<Int>) return x.length));
		var kinds:Dynamic = [A, B(2)]; // dynamic-usage-guard: allow the test is about untyped values
		Sys.println(kinds[1]);
		Sys.println(kinds.join("|"));
		var numbers:Dynamic = [3, 1, 2]; // dynamic-usage-guard: allow the test is about untyped values
		numbers.sort(function(a:Int, b:Int) return a - b);
		Sys.println(numbers);
		Sys.println(numbers.filter(function(a:Int) return a > 1));
		Sys.println(numbers.slice(1) + " " + numbers.slice(-1) + " " + numbers.concat([9]) + " " + numbers.copy());
		Sys.println(numbers.splice(0, 2) + " " + numbers);
		numbers.unshift(8); numbers.insert(1, 7); numbers.reverse();
		Sys.println(numbers + " " + numbers.shift() + " " + numbers.contains(7) + " " + numbers.remove(7) + numbers.remove(7));
		var texts:Dynamic = ["b", null]; // dynamic-usage-guard: allow the test is about untyped values
		texts.push("c");
		Sys.println(texts + " " + texts.lastIndexOf("c") + texts.length);
		var fns:Dynamic = [(i:Int) -> i + 1, i -> i * 10]; // dynamic-usage-guard: allow the test is about untyped values
		Sys.println(fns[1](7));
		var maybe:Array<Null<Int>> = [1, null];
		var m:Dynamic = maybe; // dynamic-usage-guard: allow the test is about untyped values
		m.push(null);
		m[4] = 6;
		Sys.println(maybe);
		var word:Dynamic = "Hello"; // dynamic-usage-guard: allow the test is about untyped values
		Sys.println(word.toUpperCase() + word.indexOf("l") + word.length);
		var record:Dynamic = {push: (i:Int) -> i * 2, toString: () -> "rec"}; // dynamic-usage-guard: allow the test is about untyped values
		Sys.println(record.push(4) + record.toString());
		try { var none:Dynamic = null; none.push(1); } catch (e:Dynamic) Sys.println("null"); // dynamic-usage-guard: allow the test is about untyped values
	}
}
