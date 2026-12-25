// An event bus, plugins behind interfaces, and a scheduler with cancellable jobs.
interface Plugin { var name(get, never):String; function start(bus:Bus):Void; function stop():Void; }
typedef Handler<T> = T->Void;
enum Event { Tick(n:Int); Message(from:String, text:String); Quit; }
class Subscription { final cancelAction:Void->Void; public var active(default, null) = true; public function new(f) cancelAction = f; public function cancel() { if (active) { active = false; cancelAction(); } } }
class Bus {
	final handlers:Array<Handler<Event>> = [];
	public var sent(default, null) = 0;
	public function new() {}
	public function on(h:Handler<Event>):Subscription { handlers.push(h); return new Subscription(() -> handlers.remove(h)); }
	public function send(e:Event):Void { sent++; for (h in handlers.copy()) h(e); }
}
abstract class Base implements Plugin {
	public var name(get, never):String;
	final log:Array<String>; var subs:Array<Subscription> = [];
	public function new(log) this.log = log;
	abstract function get_name():String;
	abstract function handle(e:Event):Void;
	public function start(bus:Bus) { subs.push(bus.on(handle)); log.push(name + " up"); }
	public function stop() { for (s in subs) s.cancel(); subs = []; log.push(name + " down"); }
}
class Counter extends Base { var total = 0; function get_name() return "counter"; function handle(e:Event) switch e { case Tick(n): total += n; case Quit: log.push("total " + total); case _: } }
class Echo extends Base {
	final bus:Bus; public function new(log, bus) { super(log); this.bus = bus; }
	function get_name() return "echo";
	function handle(e:Event) switch e { case Message(f, t) if (f != "echo"): bus.send(Message("echo", t.toUpperCase())); case Message(f, t): log.push('$f: $t'); case Quit: stop(); case Tick(_): }
}
class Scheduler {
	var jobs:Array<{at:Int, run:Void->Null<Int>, id:Int}> = []; var now = 0; var next = 1;
	public function new() {}
	public function add(delay:Int, run:Void->Null<Int>):Int { jobs.push({at: now + delay, run: run, id: next}); return next++; }
	public function cancel(id:Int):Bool { var before = jobs.length; jobs = jobs.filter(j -> j.id != id); return jobs.length < before; }
	public function advance(to:Int):Void {
		while (true) {
			var due:Null<{at:Int, run:Void->Null<Int>, id:Int}> = null;
			for (j in jobs) if (j.at <= to && (due == null || j.at < due.at || j.at == due.at && j.id < due.id)) due = j;
			if (due == null) break;
			now = due.at; jobs.remove(due);
			var again = due.run();
			if (again != null) jobs.push({at: now + again, run: due.run, id: due.id});
		}
		now = to;
	}
}
class Main {
	static function main() {
		var log:Array<String> = [], bus = new Bus();
		var plugins:Array<Plugin> = [new Counter(log), new Echo(log, bus)];
		for (p in plugins) p.start(bus);
		var clock = new Scheduler(), n = 0;
		clock.add(2, () -> { bus.send(Tick(++n)); return n < 4 ? 3 : null; });
		var never = clock.add(4, () -> { log.push("never"); return null; });
		clock.add(3, () -> { log.push("cancel " + clock.cancel(never) + clock.cancel(never)); return null; });
		clock.add(6, () -> { bus.send(Message("me", "hi")); return null; });
		clock.advance(5); log.push("n" + n); clock.advance(50);
		bus.send(Quit); bus.send(Message("me", "late"));
		for (p in plugins) p.stop();
		Sys.println(log.join("\n")); Sys.println(bus.sent);
	}
}
