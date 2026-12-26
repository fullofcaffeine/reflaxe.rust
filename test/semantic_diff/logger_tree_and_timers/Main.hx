enum abstract Level(Int) to Int { var Debug = 0; var Info = 1; var Warn = 2; public function label():String return switch ((cast this : Level)) { case Debug: "DBG"; case Info: "INF"; case Warn: "WRN"; } }
interface Sink { var level:Level; function write(l:Level, text:String):Void; }
class BufferSink implements Sink { public var level:Level; public final lines:Array<String> = []; public function new(level) this.level = level; public function write(l:Level, text:String):Void lines.push(l.label() + " " + text); }
class CountSink implements Sink { public var level:Level = Debug; public var seen(default, null):Map<Int, Int> = []; public function new() {} public function write(l:Level, _:String):Void seen[l] = (seen.exists(l) ? seen[l] : 0) + 1; }
class Logger {
	static var root:Null<Logger>; static public function get(?name:String):Logger { if (root == null) root = new Logger("root", null); return name == null ? root : root.child(name); }
	final kids = new Map<String, Logger>(); final parent:Null<Logger>; public final name:String; final sinks:Array<Sink> = [];
	function new(name, parent) { this.name = name; this.parent = parent; }
	public function child(n:String):Logger { var dot = n.indexOf("."); var head = dot < 0 ? n : n.substr(0, dot); var k = kids[head]; if (k == null) kids[head] = k = new Logger(name == "root" ? head : name + "." + head, this); return dot < 0 ? k : k.child(n.substring(dot + 1)); }
	public function attach(s:Sink):() -> Void { sinks.push(s); return () -> sinks.remove(s); }
	public function log(l:Level, msg:() -> String):Void { var text:Null<String> = null; var at:Null<Logger> = this; while (at != null) { for (s in at.sinks) if ((l : Int) >= (s.level : Int)) { text = text ?? name + ": " + msg(); s.write(l, text); } at = at.parent; } }
}
class Timer2 { var due = new List<{at:Float, run:Int->Void, every:Null<Float>}>(); var now = 0.0; public function new() {}
	public function after(s:Float, run:Int->Void, ?every:Float) due.add({at: now + s, run: run, every: every});
	public function advance(s:Float):Int { var end = now + s; var ran = 0; while (true) { var next:Null<{at:Float, run:Int->Void, every:Null<Float>}> = null; for (d in due) if (d.at <= end && (next == null || d.at < next.at)) next = d; if (next == null) break; due.remove(next); now = next.at; next.run(++ran); if (next.every != null) after(next.every, next.run, next.every); } now = end; return ran; } }
class Main {
	static function main() {
		var made = 0; var buf = new BufferSink(Info); var count = new CountSink();
		var off = Logger.get().attach(buf); Logger.get("net").attach(count);
		var http = Logger.get("net.http");
		http.log(Debug, () -> { made++; "open"; }); http.log(Warn, () -> { made++; "slow " + made; }); Logger.get("db").log(Debug, () -> { made++; "never"; });
		off(); http.log(Warn, () -> "after off"); buf.level = Debug; Logger.get().attach(buf); Logger.get("db.pool").log(Debug, () -> "size " + 3);
		for (l in buf.lines) Sys.println(l); Sys.println(made + " " + count.seen[Warn] + " " + count.seen[Debug] + " " + count.seen[Info]); Sys.println(Logger.get("net.http") == http);
		var t = new Timer2(); var log = []; t.after(1, n -> log.push("one" + n)); t.after(0.5, n -> { log.push("tick" + n); if (log.length > 6) throw "stop"; }, 0.5); t.after(1.2, n -> t.after(0.1, m -> log.push("nested" + m)));
		Sys.println(t.advance(2) + " " + log.join(",")); try t.advance(10) catch (e:String) Sys.println(e + " " + log.length);
	}
}
