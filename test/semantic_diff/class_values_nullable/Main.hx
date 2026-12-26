class Animal { public function new() {} }
class Dog extends Animal {}
class Plain { public function new() {} }
enum Color { Red; }
/** Classes and enums as values that can be null: in arrays, in locals and in generic code. **/
class Main {
	static function first<U>(items:Array<Null<U>>, other:U):U { var found = items[0]; return found == null ? other : found; }
	static function main() {
		Sys.println(first([null], Plain) == Plain);
		var kinds:Array<Null<Class<Animal>>> = [null, Animal];
		Sys.println(kinds[0] == null); Sys.println(kinds[1] == Animal);
		kinds.push(null); Sys.println(kinds.length + " " + (kinds[2] == null));
		Sys.println(first([null, Color], Color) == Color);
		var one:Null<Class<Plain>> = null; var list = [one]; Sys.println(list[0] == null);
		list[0] = Plain; Sys.println(list[0] == Plain);
	}
}
