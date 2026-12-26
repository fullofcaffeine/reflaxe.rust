enum State<T> { Idle; Busy(id:Int, since:Float); Done(v:T); Failed(why:Error); }
enum abstract Error(String) to String { var Timeout = "timeout"; var Refused = "refused"; public static function parse(s:String):Null<Error> return switch s { case "timeout": Timeout; case "refused": Refused; case _: null; } }
class Signal<T> { final subs:Array<{f:T->Void, once:Bool}> = []; public function new() {} public function on(f:T->Void, once = false):Void subs.push({f: f, once: once}); public function emit(v:T):Int { var n = 0; for (s in subs.copy()) { s.f(v); n++; if (s.once) subs.remove(s); } return n; } }
class Machine<T> { public var state(default, null):State<T> = Idle; public final changed = new Signal<{from:State<T>, to:State<T>}>(); var next = 1; public function new() {}
	function go(to:State<T>) { var from = state; state = to; changed.emit({from: from, to: to}); }
	public function start(now:Float):Int { switch (state) { case Busy(id, _): throw 'already busy with $id'; case _: } var id = next++; go(Busy(id, now)); return id; }
	public function finish(id:Int, v:T):Bool return switch (state) { case Busy(i, _) if (i == id): go(Done(v)); true; case _: false; }
	public function tick(now:Float, limit:Float) switch (state) { case Busy(_, t) if (now - t > limit): go(Failed(Timeout)); case _: }
	public function map<R>(f:T->R):State<R> return switch (state) { case Idle: Idle; case Busy(i, s): Busy(i, s); case Done(v): Done(f(v)); case Failed(w): Failed(w); } }
class Main {
	static function name<T>(s:State<T>):String return switch (s) { case Idle: "idle"; case Busy(i, t): "busy" + i + "@" + t; case Done(v): "done(" + v + ")"; case Failed(w): "failed: " + w; }
	static function all<T>(l:Array<State<T>>):State<Array<T>> { var out = []; for (s in l) switch (s) { case Done(v): out.push(v); case Failed(w): return Failed(w); case Idle | Busy(_, _): return Idle; } return Done(out); }
	static function main() {
		var m = new Machine<Array<Int>>(); var log:Array<String> = []; m.changed.on(c -> log.push(name(c.from) + ">" + name(c.to))); m.changed.on(_ -> log.push("first!"), true);
		var a = m.start(0.5); try m.start(1) catch (e:String) log.push(e); log.push("" + m.finish(99, [])); log.push("" + m.finish(a, [1, 2])); log.push(name(m.map(v -> v.length))); m.start(2); m.tick(2.5, 1); m.tick(9, 1); log.push(name(m.map(v -> v.join("-"))));
		for (l in log) Sys.println(l); Sys.println(name(all([Done(1), Done(2)]))); Sys.println(name(all([Done("x"), Failed(Refused), Idle]))); Sys.println(name(all([Done(1.5), Idle]))); Sys.println(Error.parse("refused") + " " + Error.parse("no")); Sys.println(switch (m.state) { case Failed(Timeout): "timed out"; case Failed(w): w; case _: "?"; });
	}
}
