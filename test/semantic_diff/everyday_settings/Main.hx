import haxe.Json;
using StringTools;
// Settings: JSON in, checked records, merged defaults, a text template and JSON out.
typedef Limits = {?cpu:Float, ?memory:Int, ?tags:Array<String>};
typedef Service = {name:String, port:Int, ?limits:Limits, ?env:haxe.DynamicAccess<String>, ?enabled:Bool};
typedef Config = {version:Int, services:Array<Service>, ?owner:{name:String, ?mail:String}};
class Invalid extends haxe.Exception { public final path:String; public function new(path, message) { super(message); this.path = path; } }
class Main {
	static function need(ok:Bool, path:String, message:String) if (!ok) throw new Invalid(path, message);
	static function check(c:Config):Config {
		need(c.version == 2, "version", 'unsupported ${c.version}');
		var ports = new Map<Int, String>();
		for (i => s in c.services) {
			need(s.name != null && s.name != "", 'services[$i].name', "missing");
			need(!ports.exists(s.port), 'services[$i].port', 'used by ${ports[s.port]}');
			ports[s.port] = s.name;
		}
		return c;
	}
	static function merged(s:Service, base:Limits):Limits return {cpu: s.limits?.cpu ?? base.cpu, memory: s.limits?.memory ?? base.memory, tags: (base.tags ?? []).concat(s.limits?.tags ?? [])};
	static function render(text:String, vars:Map<String, String>):String return ~/\$\{([a-zA-Z.]+)(:([^}]*))?\}/g.map(text, r -> vars[r.matched(1)] ?? r.matched(3) ?? "?" + r.matched(1));
	static function load(text:String):String {
		return try { var c = check(Json.parse(text)); 'ok ${c.services.length} ${c.owner?.mail ?? c.owner?.name ?? "nobody"}'; }
		catch (e:Invalid) '${e.path}: ${e.message}' catch (e:haxe.Exception) "not json";
	}
	static function main() {
		Sys.println(load('{"version":2,"services":[{"name":"a","port":1}],"owner":{"name":"Ann"}}'));
		Sys.println(load('{"version":1,"services":[]}')); Sys.println(load('{"version":2,"services":[{"name":"a","port":1},{"name":"b","port":1}]}')); Sys.println(load('{"version":2,"services":[{"port":1}]}')); Sys.println(load('{"version'));
		var c:Config = check(Json.parse('{"version":2,"services":[{"name":"web","port":80,"limits":{"cpu":1.5,"tags":["x"]},"env":{"HOME":"/srv","A":"1"}},{"name":"db","port":5432,"enabled":false}]}'));
		for (s in c.services) {
			var l = merged(s, {cpu: 0.5, memory: 256, tags: ["all"]});
			var vars = ["name" => s.name, "port" => "" + s.port, "limits.cpu" => "" + l.cpu];
			if (s.env != null) for (k => v in s.env) vars["env." + k] = v;
			Sys.println(render("${name}:${port} cpu=${limits.cpu} home=${env.HOME:none} ${missing}", vars) + " " + l.memory + " " + l.tags + " " + (s.enabled ?? true));
		}
		c.services[1].limits = {memory: 1024}; c.services[0].env["B"] = "two"; c.services[0].env.remove("A");
		c.services = c.services.filter(s -> s.enabled != false || s.limits.memory > 1000);
		var again:Config = Json.parse(Json.stringify(c)); Sys.println(again.services[1].limits.memory + " " + again.services[0].env["B"] + " " + again.services[0].env.exists("A") + " " + again.services.length);
		Sys.println(Json.stringify([1, 2.5, -0.125, 1e21]) + Json.stringify("tab\t\"q\" \\ é\n") + Json.stringify({only: [null, true]}));
	}
}
