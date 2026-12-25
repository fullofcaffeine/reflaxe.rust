// A command line parser with typed options, sub-commands, defaults and help text.
using StringTools;

typedef Opt = {name:String, ?short:String, ?help:String, kind:Kind};
enum Kind { Flag; Text(?fallback:String); Number(min:Int, max:Int, fallback:Int); Choice(values:Array<String>); }
enum abstract Level(Int) from Int to Int { var Quiet = 0; var Normal = 1; var Loud = 2; @:op(A > B) static function gt(a:Level, b:Level):Bool; }

class Args {
	final values = new Map<String, String>(); public final rest:Array<String> = []; public final errors:Array<String> = [];
	public function new() {}
	public function set(k:String, v:String) values.set(k, v);
	public function has(k) return values.exists(k);
	public function text(k:String, ?or:String):Null<String> return values.exists(k) ? values[k] : or;
	public function int(k:String, or = 0):Int { var v = values[k]; return v == null ? or : Std.parseInt(v) ?? or; }
}

class Command {
	public final name:String; final options:Array<Opt>; final run:Args->String;
	public function new(name:String, options:Array<Opt>, run:Args->String) { this.name = name; this.options = options; this.run = run; }
	function find(key:String):Null<Opt> { for (o in options) if (o.name == key || o.short == key) return o; return null; }
	public function parse(argv:Array<String>):Args {
		var out = new Args(), queue = argv.copy();
		while (queue.length > 0) {
			var arg = queue.shift();
			if (!arg.startsWith("-") || arg == "-") { out.rest.push(arg); continue; }
			if (arg == "--") { for (r in queue) out.rest.push(r); break; }
			var body = arg.startsWith("--") ? arg.substr(2) : arg.substr(1), eq = body.indexOf("="), inlineValue:Null<String> = null;
			if (eq >= 0) { inlineValue = body.substring(eq + 1); body = body.substring(0, eq); }
			var opt = find(body);
			if (opt == null) { out.errors.push('unknown option $arg'); continue; }
			switch opt.kind {
				case Flag: out.set(opt.name, inlineValue ?? "true");
				case Text(_) | Number(_, _, _) | Choice(_):
					var v = inlineValue != null ? inlineValue : queue.shift();
					if (v == null) { out.errors.push('--${opt.name} needs a value'); continue; }
					switch opt.kind {
						case Number(lo, hi, _): var n = Std.parseInt(v); if (n == null || n < lo || n > hi) out.errors.push('--${opt.name}: $v is not in $lo..$hi'); else out.set(opt.name, '$n');
						case Choice(vs) if (!vs.contains(v)): out.errors.push('--${opt.name}: expected ${vs.join("|")}');
						default: out.set(opt.name, v);
					}
			}
		}
		for (o in options) if (!out.has(o.name)) switch o.kind { case Text(f) if (f != null): out.set(o.name, f); case Number(_, _, f): out.set(o.name, Std.string(f)); case Choice([first]) | Choice([first, _]): out.set(o.name, first); case _: }
		return out;
	}
	public function help():String return name + "\n" + [for (o in options) "  " + ((o.short != null ? '-${o.short}, ' : "    ") + '--${o.name}').rpad(" ", 16) + (switch o.kind { case Flag: "flag"; case Text(null): "text"; case Text(f): 'text [$f]'; case Number(a, b, f): '$a..$b [$f]'; case Choice(v): v.join("|"); }) + (o.help == null ? "" : " - " + o.help)].join("\n");
	public function invoke(argv) { var a = parse(argv); return a.errors.length > 0 ? "error: " + a.errors.join("; ") : run(a); }
}

class Main {
	static function level(a:Args):Level return a.has("quiet") ? Quiet : a.int("jobs") > 4 ? Loud : Normal;
	static function main() {
		var build = new Command("build", [{name: "out", short: "o", kind: Text("bin"), help: "output folder"}, {name: "jobs", short: "j", kind: Number(1, 16, 2)}, {name: "quiet", kind: Flag}, {name: "mode", kind: Choice(["debug", "release"])}, {name: "tag", kind: Text()}],
			a -> '${a.text("out")} ${a.int("jobs")} ${a.has("quiet")} ${a.text("mode")} ${a.text("tag", "none")} [${a.rest.join(",")}] ${(level(a) : Int)} ${level(a) > Normal}');
		Sys.println(build.help());
		for (line in ["", "src -o dist -j 8", "--jobs=99", "--mode release --quiet a -- --b -c", "--what -o", "--mode fast", "--tag=v1=2 - x", "-j abc"])
			Sys.println(build.invoke(line == "" ? [] : line.split(" ")));
	}
}
