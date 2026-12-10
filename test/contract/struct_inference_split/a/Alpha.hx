package a;

import shapes.Cell;
import shapes.Money;
import shapes.Point;

class Alpha {
	public static function samePoint(p:Point, q:Point):Bool {
		return p == q;
	}

	public static function bump(cells:Array<Cell>):Void {
		var i = 0;
		cells[i] = new Cell(cells[i].v + 1);
	}

	public static function total(items:Array<Money>):Money {
		var sum = new Money(0);
		for (item in items)
			sum = sum.plus(item);
		return sum;
	}
}
