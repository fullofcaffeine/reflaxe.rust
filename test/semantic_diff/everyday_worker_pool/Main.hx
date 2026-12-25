import sys.thread.*;
// Threads: a worker pool, a pipeline over a queue, and shared totals under a mutex.
class Pool { final jobs = new Deque<Null<Void->Void>>(); final done = new Lock(); final size:Int;
	public function new(size:Int) { this.size = size; for (_ in 0...size) Thread.create(() -> { while (true) { var j = jobs.pop(true); if (j == null) break; try j() catch (e:haxe.Exception) {} } done.release(); }); }
	public function run(j:Void->Void) jobs.add(j);
	public function finish():Bool { for (_ in 0...size) jobs.add(null); for (_ in 0...size) if (!done.wait(10)) return false; return true; } }
class Tally { final lock = new Mutex(); final counts = new Map<String, Int>(); public function new() {}
	public function add(k:String, n:Int) { lock.acquire(); counts[k] = (counts[k] ?? 0) + n; lock.release(); }
	public function text() { var ks = [for (k in counts.keys()) k]; ks.sort(Reflect.compare); return [for (k in ks) k + "=" + counts[k]].join(" "); } }
class Main {
	static function prime(n:Int) { if (n < 2) return false; var d = 2; while (d * d <= n) { if (n % d == 0) return false; d++; } return true; }
	static function main() {
		var pool = new Pool(4), tally = new Tally(), results:Array<Int> = [for (_ in 0...10) 0], lock = new Mutex();
		for (part in 0...10) pool.run(() -> { var c = 0; for (n in part * 1000...(part + 1) * 1000) if (prime(n)) c++; lock.acquire(); results[part] = c; lock.release(); tally.add(part % 2 == 0 ? "even" : "odd", c); if (part == 3) throw "job failed"; });
		Sys.println(pool.finish() + " " + results.join(",") + " " + tally.text());
		var main = Thread.current(); var words = new Deque<String>();
		Thread.create(() -> { var out = []; while (true) { var w = words.pop(true); if (w == "") break; out.push(w.toUpperCase()); } main.sendMessage(out.join("-")); });
		for (w in ["red", "green", "blue", ""]) words.add(w);
		var got:String = Thread.readMessage(true); Sys.println(got);
		var local = new Tls<String>(); local.value = "one"; var l = new Lock(); var other:Null<String> = ""; Thread.create(() -> { other = local.value; local.value = "two"; l.release(); }); l.wait(); Sys.println(local.value + " " + (other == null));
		Sys.println(new Lock().wait(0.01));
	}
}
