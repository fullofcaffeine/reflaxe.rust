// A small event bus with typed events and unsubscribe.
enum Event { Login(user:String); Logout(user:String); Purchase(user:String, amount:Float, items:Array<String>); }
typedef Handler = Event->Void;
class Bus {
	var handlers:Array<Handler> = [];
	public var sent(default, null) = 0;
	public function new() {}
	public function on(h:Handler):Void->Void { handlers.push(h); return () -> handlers.remove(h); }
	public function send(e:Event) { sent++; for (h in handlers.copy()) h(e); }
}
class Stats {
	final totals = new Map<String, Float>();
	final online:Array<String> = [];
	public function new(bus:Bus) { bus.on(handle); }
	function handle(e:Event) switch e {
		case Login(u) if (!online.contains(u)): online.push(u);
		case Login(_):
		case Logout(u): online.remove(u);
		case Purchase(u, amount, items): totals[u] = (totals.exists(u) ? totals[u] : 0) + amount * items.length;
	}
	public function report() { var names = [for (k in totals.keys()) k]; names.sort(Reflect.compare); return [for (n in names) '$n=${totals[n]}'].join(";") + " online:" + online.join(","); }
}
class Main {
	static function main() {
		var bus = new Bus(); var stats = new Stats(bus); var log = [];
		var off = bus.on(e -> log.push(Std.string(e)));
		bus.send(Login("ann")); bus.send(Login("bob")); bus.send(Login("ann"));
		bus.send(Purchase("ann", 2.5, ["pen", "ink"]));
		off(); bus.send(Purchase("bob", 1, ["cup"])); bus.send(Logout("bob"));
		Sys.println(log.join("\n")); Sys.println(stats.report()); Sys.println(bus.sent);
	}
}
