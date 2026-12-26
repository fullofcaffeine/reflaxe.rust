import haxe.ds.Option;

enum G<T> {
	W(o:Null<Option<T>>);
	Two(a:Null<Int>, b:Null<T>);
	End;
}

// A case that holds only null says nothing about the enum's type, so the program names it.
class Main {
	static function text<T>(g:G<T>):String return Std.string(g);

	static function open<T>(value:T):String return Std.string((W(null) : G<T>)) + text((Two(1, null) : G<T>));

	static function main() {
		Sys.println(Std.string((W(null) : G<Int>)));
		Sys.println(Std.string((Two(null, null) : G<String>)));
		Sys.println(text((W(null) : G<Array<Int>>)));
		var list:Array<G<Float>> = [W(Some(1.5)), W(null), End];
		Sys.println(list.length + " " + list);
		Sys.println(Std.string((End : G<String>)) + open(1) + open("a"));
		var untyped_:Dynamic = (W(null) : G<Bool>); // dynamic-usage-guard: allow an enum value kept without a type
		Sys.println(Std.string(untyped_));
	}
}
