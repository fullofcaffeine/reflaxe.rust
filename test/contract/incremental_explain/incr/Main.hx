package incr;

/**
	Starting point of `test/scripts/incremental-explain.test.js`. The test copies this package to a scratch
	folder, compiles it through a compile server, then edits it one step at a time (see the test's `steps`).
	`haxe.Exception` is used so that one emitted std type is typed before the re-typed hook exists.
**/
class Main {
	static function main():Void {
		var shapes:Array<Shape> = [new Shape()];
		for (shape in shapes)
			trace(shape.area());
		var box = new Box(3);
		trace(box.label);
		trace(Util.compute(box));
		trace(Tree.size());
		var counts = new haxe.ds.StringMap<Int>();
		counts.set("a", 1);
		trace(counts.exists("a"));
		trace(counts.get("a"));
		trace(Mode.Fast);
		trace(Holder.sum(new Point(1, 2)));
		trace(CoordUser.sum(new Coord(3, 4)));
		trace(Catcher.run());
		trace(new Crash());
		trace(new Meters(1.5).doubled());
		trace(new Gen<Int>(4).get());
		var names = new Names();
		trace(names.fooBar());
		trace(NamesUser.use(names));
		var problem = new Problem("odd");
		trace(problem.details());
		var matcher:Matcher = new StrictMatcher();
		trace(matcher.same(1, 1));
		trace(new Renamed().value());
		trace(new Queue().add(4));
		trace(Early.value());
		trace(Lookup.found());
		try {
			throw new haxe.Exception("stop");
		} catch (e:haxe.Exception) {
			trace(e.message);
		}
	}
}
