import a.Alpha;
import b.Beta;
import shapes.Cell;
import shapes.Money;
import shapes.Point;
import shapes.Stamp;
import shapes.Tag;

/**
	Value-struct inference walked class by class (step 9b, `test/scripts/struct-inference-split.test.js`).

	Every candidate in `shapes` is used from two classes in different modules, `a.Alpha` and `b.Beta`,
	which are walked in that order. `Point` is rejected by both, and keeps `Alpha`'s reason. `Cell` is
	written by index in `Alpha` and shortened in `Beta`. `Beta` reads `Tag.stamp` with a constant
	`Reflect.field`, which rejects `Stamp`, and so `Tag`, which holds it. `Money` is accepted.
**/
class Main {
	static function main() {
		var p = new Point(1, 2);
		Sys.println(Alpha.samePoint(p, p));
		Sys.println(Beta.keep(p) != null);
		var cells = [new Cell(1), new Cell(2)];
		Alpha.bump(cells);
		Beta.drop(cells);
		Sys.println(cells.length);
		Sys.println(Beta.tagStamp(new Tag(7, new Stamp(1))));
		Sys.println(Alpha.total([new Money(1), new Money(2)]).cents + Beta.fee(new Money(1)).cents);
	}
}
