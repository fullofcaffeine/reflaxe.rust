import haxe.ds.Option;

class Point { public function new() {} }

enum Shape {
	A(m:haxe.ds.IntMap<Int>);
	B(o:Option<Point>);
	C(o:Option<Array<Int>>);
	D(o:Option<haxe.ds.StringMap<Int>>, n:Int);
	E(o:Null<Int>, s:Option<Shape>);
	F(o:Null<Option<Point>>, n:Null<Option<Int>>);
}

enum Chain { End; Link(?next:Option<Chain>); }

enum Tagged<T> { Tag(o:Option<T>, v:T); }

// A case of `Option` inside an enum: metal stores it as Rust's `Option`, which also stands for `Null<T>`.
class Main {
	static function main() {
		var ints = new haxe.ds.IntMap<Int>();
		ints.set(1, 2);
		var names = new haxe.ds.StringMap<Int>();
		names.set("k", 1);
		var deep = E(null, None);
		for (i in 0...6)
			deep = E(i, Some(deep));
		for (shape in [A(ints), B(Some(new Point())), B(None), C(Some([4])), D(Some(names), 3), D(None, 4), E(5, Some(E(null, None))), deep, F(null, null),
			F(None, None), F(Some(new Point()), Some(1))])
			Sys.println(Std.string(shape));
		var chain = Link(null);
		for (i in 0...6) {
			Sys.println(Std.string(chain));
			chain = Link(Some(chain));
		}
		Sys.println([Link(None), Link(Some(End)), Link()]);
		Sys.println(Tag(Some("t"), "u"));
		Sys.println([Tag(None, 1.5), Tag(Some(2.5), 0)]);
	}
}
