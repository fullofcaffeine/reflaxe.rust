class Box { public var v:Int; public final list:Array<Int> = [0, 0, 0]; public function new(v) this.v = v; }
class Main {
	static var log:Array<String> = [];
	static final shared = [0, 0, 0, 0];
	static final box = new Box(1);
	static function note<T>(name:String, v:T):T { log.push(name); return v; }
	static function getBox():Box { log.push("box"); return box; }
	static function getList():Array<Int> { log.push("list"); return shared; }
	static function flush() { Sys.println(log.join(" ")); log = []; }
	static function main() {
		var arr = [for (i in 0...5) i]; var i = 0;
		arr[i++] = arr[i] + 10; Sys.println(arr);
		arr[i] = i++; Sys.println(arr);
		arr[i++] = i++; Sys.println(arr); Sys.println(i);
		var names = ["a", "b", "c"]; var n = 0; names[n++] = names[n] + n; Sys.println(names);
		shared[note("i", 1)] = note("v", 5); flush();
		getList()[note("i", 2)] = note("v", 6); flush();
		getBox().v = note("v", 7); flush();
		getBox().list[note("i", 1)] = note("v", 8); flush();
		getBox().v += note("v", 1); flush();
		getList()[note("i", 2)] += note("v", 1); flush();
		Sys.println(shared + " " + box.v + " " + box.list);
		var j = 0; var bump = () -> { j++; return 9; }; shared[j] = bump(); Sys.println(shared);
		var m = new Map<Int, Int>(); var k = 0; m[k++] = k; m[k++] = k * 10; Sys.println(m[0] + " " + m[1]);
		var grid = [[0, 0], [0, 0]]; var r = 0; grid[r++][r] = r + 4; Sys.println(grid);
		var last = shared[note("i", 3)] = note("v", 2); flush(); Sys.println(last);
		var rec = {a: 0}; function getRec() { log.push("rec"); return rec; } getRec().a = note("v", 3); flush(); Sys.println(rec.a);
		var sum = note("x", 1) + note("y", 2) * note("z", 3); flush(); Sys.println(sum);
	}
}
