// Array elements assigned in statements, whose value nobody reads (haxe_rust-yo5t).
class Row { public var cells:Array<String> = []; public var last:Null<String>; public function new() {} public function set(i:Int, v:String) { cells[i] = v; last = cells[i]; cells[i + 1] = last + "!"; } }
class Main { static function make(n:Int):Array<String> { var a = []; for (i in 0...n) a[i] = "v" + i; return a; }
  static function main() {
    var r = new Row(); r.set(0, "x"); r.set(3, "y"); Sys.println(r.cells.length + r.cells[4]);
    var a = make(3); var t = "t"; a[1] = t; a[2] = a[1]; a[0] = a[2] = t + "2"; Sys.println(a.join(",") + t);
    var rows = [new Row(), new Row()]; rows[0] = rows[1]; rows[0].set(0, "z"); Sys.println(rows[1].cells[0]);
    var grid = [[1, 2], [3]]; grid[1] = grid[0]; grid[1][0] = 9; Sys.println(grid[0][0] + grid.length);
    var fs:Array<Void->String> = []; for (i in 0...2) fs[i] = () -> t + i; Sys.println(fs[1]());
    var n:Array<Null<Int>> = [1]; var q:Null<Int> = null; n[0] = q; n[2] = 5; Sys.println(n.length + " " + n[0]);
    var f:Array<Float> = [1.5]; var k = 3; f[0] = k; Sys.println(f[0]);
  } }
