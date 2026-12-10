package b;

import shapes.Cell;
import shapes.Money;
import shapes.Point;
import shapes.Tag;

class Beta {
	public static function keep(p:Point):Any {
		return p;
	}

	public static function drop(cells:Array<Cell>):Void {
		cells.pop();
	}

	public static function tagStamp(tag:Tag):Bool {
		return Reflect.field(tag, "stamp") != null;
	}

	public static function fee(m:Money):Money {
		return m.plus(new Money(5));
	}
}
