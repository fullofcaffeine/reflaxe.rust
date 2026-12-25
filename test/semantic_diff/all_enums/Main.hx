// The constructors without arguments of an enum, in the order of their declaration.
enum Day { Mon; Tue; Note(s:String); Wed; }
enum Opt<T> { No; Yes(v:T); }

class Main {
	static function main() {
		Sys.println(Type.allEnums(Day));
		for (d in Type.allEnums(Day))
			Sys.println(Type.enumIndex(d));
		var none:Array<Opt<Int>> = Type.allEnums(Opt);
		Sys.println(none.length + " " + none[0]);
		Sys.println(Type.allEnums(Day).indexOf(Wed));
	}
}
