import haxe.ds.Vector;
enum Cell { Empty; Piece(owner:Int); }
enum Plain { One; Two; }
class Board {
	public final cells:Vector<Cell>;
	public function new(size:Int) { cells = new Vector(size); }
	public function text():String { var out = ""; for (cell in cells) out += cell == null ? "?" : switch cell { case Empty: "."; case Piece(owner): "" + owner; }; return out; }
}
class Main {
	static function main() {
		var board = new Board(4);
		Sys.println(board.text());
		board.cells[1] = Piece(3); board.cells[2] = Empty;
		Sys.println(board.text() + " " + board.cells.length + " " + (board.cells[0] == null));
		for (i in 0...board.cells.length) board.cells[i] = i % 2 == 0 ? Empty : Piece(i);
		Sys.println(board.text());
		var copy = board.cells.copy(); copy[0] = Piece(9);
		Sys.println(copy.toArray() + " " + board.text());
		var plain = [One, Two]; plain.resize(1); Sys.println(plain.length);
		var filled = new Vector<Plain>(2, Two); Sys.println(filled[1] == Two);
	}
}
