using StringTools;
using Lambda;
enum abstract Level(Int) from Int to Int { var Debug = 0; var Info = 1; var Warn = 2;
	@:op(A >= B) static function atLeast(a:Level, b:Level):Bool;
	public function label():String return switch (abstract) { case Debug: "DEBUG"; case Info: "INFO"; case Warn: "WARN"; case _: "?"; } }
typedef Entry = { level:Level, message:String, ?tags:Array<String>, ?data:Map<String, Int> }
interface Sink { function write(entry:Entry):Void; var name(get, never):String; }
abstract class BaseSink implements Sink {
	public var name(get, never):String; final minimum:Level; var written = 0;
	function new(minimum:Level) this.minimum = minimum;
	abstract function get_name():String;
	abstract function emit(line:String):Void;
	public function write(entry:Entry):Void { if (entry.level >= minimum) { written++; emit(format(entry)); } }
	function format(entry:Entry):String {
		var tags = entry.tags?.join("|") ?? "none";
		var data = entry.data == null ? "" : " {" + [for (key => value in entry.data) '$key=$value'].join(", ") + "}";
		return '[${entry.level.label().rpad(" ", 5)}] ${entry.message} <$tags>$data';
	}
	public function toString():String return '$name($written)';
}
class MemorySink extends BaseSink { public final lines:Array<String> = [];
	public function new(minimum:Level = Info) super(minimum);
	function get_name():String return "memory";
	function emit(line:String):Void lines.push(line); }
class CountingSink extends MemorySink { public var chars(default, null):Int = 0;
	public function new() super(Debug);
	override function get_name():String return "counting " + super.get_name();
	override function emit(line:String):Void { super.emit(line.toUpperCase()); chars += line.length; } }
class Logger {
	final sinks:Array<Sink>; final filters:Array<Entry->Bool> = [];
	public function new(...sinks:Sink) this.sinks = sinks.toArray();
	public function filter(test:Entry->Bool):Logger { filters.push(test); return this; }
	public function log(level:Level, message:String, ?tags:Array<String>, ?data:Map<String, Int>):Bool {
		var entry:Entry = {level: level, message: message};
		if (tags != null) entry.tags = tags;
		if (data != null) entry.data = data;
		if (filters.exists(test -> !test(entry))) return false;
		for (sink in sinks) sink.write(entry);
		return true;
	}
}
class Main {
	static function main() {
		var memory = new MemorySink(), counting = new CountingSink();
		var logger = new Logger(memory, counting).filter(entry -> !entry.message.startsWith("skip")).filter(e -> e.tags == null || !e.tags.contains("secret"));
		Sys.println([logger.log(Debug, "start"), logger.log(Info, "loaded", ["io", "fs"]), logger.log(Warn, "skip me"), logger.log(Warn, "disk", null, ["free" => 12]), logger.log(Info, "key", ["secret"])]);
		for (line in memory.lines) Sys.println(line);
		for (line in counting.lines) Sys.println(line);
		Sys.println(memory + " " + counting + " " + counting.chars);
		var byLevel = new Map<Int, Array<String>>();
		for (line in counting.lines) { var key = line.indexOf("]"); if (!byLevel.exists(key)) byLevel[key] = []; byLevel[key].push(line.substr(key + 2, 4)); }
		Sys.println([for (key in byLevel.keys()) key + ":" + byLevel[key].join("+")]);
	}
}
