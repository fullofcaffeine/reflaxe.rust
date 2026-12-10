import a.Alpha;
import c.Gamma;
import shapes.Cell;
import shapes.Money;
import shapes.Point;

/**
	A class lookup by a computed name in `c.Gamma` rejects every candidate still open, after `a.Alpha`
	has rejected `Point` for its own reason.
**/
class ReflectMain {
	static function main() {
		var p = new Point(1, 2);
		Sys.println(Alpha.samePoint(p, p));
		var cells = [new Cell(1)];
		Alpha.bump(cells);
		Sys.println(Alpha.total([new Money(3)]).cents);
		Sys.println(Gamma.exists("shapes.Money"));
	}
}
