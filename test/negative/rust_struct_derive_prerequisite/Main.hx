@:rustStruct @:rustDerive(["Eq"]) final class Cell {
	public final row:Int;

	public function new(row:Int) {
		this.row = row;
	}
}

class Main {
	static function main() {
		Sys.println(new Cell(1).row);
	}
}
