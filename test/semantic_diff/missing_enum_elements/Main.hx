enum Cell {
	Empty;
	Text(text:String);
	Number(value:Float);
}

enum Side {
	Left;
	Right;
}

typedef Slot = {cell:Cell};

/** An element beyond the end of an array of enum values, read into a variable first. **/
class Table {
	final rows:Array<Array<Cell>>;

	public function new(rows:Array<Array<Cell>>)
		this.rows = rows;

	function cell(row:Int, column:Int):Cell
		return rows[row][column];

	public function show(row:Int, column:Int):String {
		var found = cell(row, column);
		return found == null ? "" : switch (found) {
			case Empty: "-";
			case Text(text): text;
			case Number(value): "" + value;
		}
	}

	public function numbers(column:Int):Int {
		var count = 0;
		for (row in rows)
			switch (row[column]) {
				case Number(_):
					count++;
				case null | Empty | Text(_):
			}
		return count;
	}
}

class Main {
	static function named(sides:Array<Side>, index:Int):String {
		var side = sides[index];
		if (side != null)
			return side.getName();
		return "none";
	}

	static function kind(cells:Array<Cell>, index:Int):String
		return switch (cells[index]) {
			case null: "null";
			case Empty | Text(_): "text";
			case Number(value) if (value > 1): "big";
			case Number(_): "number";
		}

	static function main() {
		var table = new Table([[Text("a"), Number(1.5), Empty], [Text("b")], [Number(2)]]);
		for (row in 0...3)
			Sys.println([for (column in 0...3) table.show(row, column)].join("|"));
		Sys.println(table.numbers(0) + " " + table.numbers(1) + " " + table.numbers(7));

		var sides = [Left, Right];
		Sys.println(named(sides, 1) + " " + named(sides, 2) + " " + named([], 0));

		var cells = [Number(1), Number(4), Empty];
		Sys.println([for (i in 0...5) kind(cells, i)].join(" "));

		var slot:Slot = {cell: cells[9]};
		Sys.println((slot.cell == null) + " " + (cells.pop() == Empty) + " " + cells.length);

		var last = cells[cells.length];
		cells.push(Text("new"));
		Sys.println((last == null) + " " + (cells[2] == null) + " " + cells);
		try {
			switch (sides[5]) {
				case Left:
					Sys.println("left");
				case Right:
					Sys.println("right");
			}
		} catch (error:haxe.Exception) {
			Sys.println("no side");
		}
	}
}
