package reflaxe.rust.incremental;

#if macro
import haxe.crypto.Md5;
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type.BaseType;
import sys.FileSystem;
import reflaxe.rust.facts.EffectLedger;
import reflaxe.rust.incremental.StartupCache.StartupCaches;
import reflaxe.rust.facts.EffectLedger.EffectKind;
import reflaxe.rust.facts.EffectLedger.UnitEffects;
import reflaxe.rust.facts.FactQuery;
import reflaxe.rust.facts.FactReadLog;

/** One class's or enum's saved output, kept by the compile server between requests. **/
typedef CachedUnit = {
	/** The generated file, relative to the crate root (`src/pack/name.rs`). **/
	var outputFile:String;

	/** The printed file. **/
	var text:String;

	/** What the unit left for end-of-compile output (`EffectLedger`). **/
	var effects:UnitEffects;

	/** The whole-program questions its Rust depended on: `query<TAB>key` to answer (`FactReadLog`). **/
	var reads:Map<String, String>;

	/** The typing mark of the class or enum the entry was stored from (`UnitCache.markTyped`). **/
	var token:String;
}

/**
	UnitCache

	Why
	- Incremental generation step 10a (docs/incremental-generation.md, section 4a): the compile server
	  keeps each class's generated Rust, so a later request can reuse it instead of lowering and printing
	  the class again. Step 10a-3 keeps and checks the entries; step 10a-4 reuses them.

	What
	- `-D reflaxe_rust_incremental_check` keeps an entry for every class and enum unit that may be cached,
	  decides at the end of `onCompileStart` which entries still hold (`plan`), and at the end of output
	  compares every entry that held with what this request generated again (`commit`). A difference is an
	  internal compiler error naming the unit and the first differing row, and it empties the cache; the
	  request's own output is always the fresh one.
	- `-D reflaxe_rust_incremental` keeps the same entries and reuses each one that holds: the unit is not
	  lowered or printed; its saved effects and reads are installed when its turn comes in the compile
	  order (`RustCompiler.compileClassImpl`), its saved warnings are raised again, and the output
	  iterator writes its saved text. With both defines, the check wins and nothing is reused.
	- `-D reflaxe_rust_incremental_check_tamper` (test only) changes the text of the first entry that holds,
	  so a test can show that the comparison stops the request.
	- `-D reflaxe_rust_incremental_log` writes `incremental_log.txt`: each generated unit and whether its
	  entry held, or why not.
	- An entry holds when all of these do (section 4a.2, rules 1 to 6, with rules 1 and 2 replaced by the
	  mark):
	  1. Haxe did not type the class or enum again since the entry was stored. The build hook that
	     `RetypedLog` installs marks every class and enum while Haxe builds it, with a token unique to that
	     typing (`@:reflaxeRustTyping("token")`), and the entry keeps the token. Haxe keeps typed classes
	     between requests and restores each cached class's metadata as it was after typing, so the mark
	     stays; typing the module again builds a new class with a new token. A different token therefore
	     means Haxe typed the class again: after an edit, in a request that failed, or as another class
	     that takes the same Rust path with `@:native`. A class without a mark was typed without the hook
	     (by an initialization macro that runs before the compiler's, by Haxe itself, as a `@:generic`
	     instance, or in a request without the define), or a macro removed the mark; it gets no entry
	     (`not tracked`).
	   Not supported: Haxe's experimental `Retype` module check policy
	   (`CompilationServer.setModuleCheckPolicy`), which types a module again in place and would keep the
	   old marks.
	  2. It is not the main class, which embeds whole-program lists.
	  3. Every saved read gets the same answer now, asked by key (`RustCompiler.answerFact`).
	  4. Every saved Dynamic crossing use and owned array names a saved action of this request.
	  5. The unit's file is printed by this unit alone in this request.

	How
	- `entries` and `buildKey` are `@:persistent` plain data (strings, numbers, maps). Haxe keeps them for
	  the life of the compile server, even when the compiler's own source changes.
	- The build key holds the Haxe version, the working folder, the command-line arguments (without
	  `--display` and its position), the class paths, the defines (all without the log and incremental
	  switches) and a fingerprint of the compiler's source files (path, size and modification time of
	  every `.hx` file of reflaxe.rust and Reflaxe). A different key empties the cache, and so does a
	  request without the incremental define.
	- Haxe starts a new macro context when the define set changes, which also empties the cache. Its
	  typed classes keep their marks, so after switching back the first request stores entries again and
	  the second can reuse them.
**/
class UnitCache {
	/** Whether entries are kept (`-D reflaxe_rust_incremental` or `-D reflaxe_rust_incremental_check`). **/
	public static var enabled(default, null):Bool = false;

	/** `-D reflaxe_rust_incremental` without the check: entries that hold are reused. **/
	public static var reusing(default, null):Bool = false;

	/** `-D reflaxe_rust_incremental_check`: compare every entry that held with this request's output. **/
	public static var checking(default, null):Bool = false;

	/** `-D reflaxe_rust_incremental_log`: write `incremental_log.txt`. **/
	public static var logging(default, null):Bool = false;

	@:persistent static var entries:Map<String, CachedUnit> = [];
	@:persistent static var buildKey:String = "";

	/** The form of the runtime that the saved text was written for (`ThreadModel`). **/
	@:persistent static var savedForm:String = "";

	/** The metadata the build hook puts on every class and enum it builds (`markTyped`). **/
	static inline final mark = ":reflaxeRustTyping";

	/** Unique to this request, so tokens never repeat, even after Haxe starts a new macro context. **/
	static var request:String = "";

	static var typings:Int = 0;

	/** The plan's verdict for every entry, from its reads: `reusable` or why not. **/
	static var planned:Map<String, String> = [];

	/** Every unit printed in this request: its file, text, typed declaration, and whether another unit prints into the file too. **/
	static var printed:Map<String, {file:String, text:String, type:BaseType, shared:Bool}> = [];

	/** The final verdict of every printed unit, decided once per request (`verdicts`). **/
	static var decided:Null<Map<String, String>> = null;

	/** Output files that more than one class or enum of this request would print into (rule 5). **/
	static var sharedFiles:Map<String, Bool> = [];

	/** Units reused in this request. **/
	static var reused:Map<String, Bool> = [];

	/** Whether any unit was reused in this request. **/
	public static var reusedAny(default, null):Bool = false;

	/** Switches that change only logs or checks, never the generated Rust. **/
	static final ignoredDefines:Array<String> = [
		"reflaxe_rust_incremental_check", "reflaxe_rust_incremental_check_tamper", "reflaxe_rust_incremental_log", "reflaxe_rust_facts_log",
		"reflaxe_rust_retyped_log", "reflaxe_rust_effect_ledger_log"
	];

	/** Runs in the initialization macro of every request, before typing. **/
	public static function install():Void {
		checking = Context.defined("reflaxe_rust_incremental_check");
		reusing = !checking && Context.defined("reflaxe_rust_incremental");
		enabled = checking || reusing;
		logging = enabled && Context.defined("reflaxe_rust_incremental_log");
		planned = [];
		printed = [];
		decided = null;
		sharedFiles = [];
		reused = [];
		reusedAny = false;
		request = Std.string(Sys.time()) + "-" + Std.random(0x3fffffff);
		typings = 0;
		if (!enabled) {
			// Free the saved text; a later request with the define starts a new cache anyway.
			entries = [];
			buildKey = "";
			StartupCaches.beginRequest(false);
			return;
		}
		var key = currentBuildKey();
		var keep = key == buildKey;
		if (!keep) {
			entries = [];
			buildKey = key;
		}
		StartupCaches.beginRequest(keep);
	}

	/**
		Called by the build hook while Haxe builds a class or enum: marks it with a token unique to this
		typing. Haxe keeps the mark for as long as it keeps the typed class.
	**/
	public static function markTyped(meta:haxe.macro.Type.MetaAccess):Void {
		if (!enabled)
			return;
		meta.remove(mark);
		meta.add(mark, [{expr: EConst(CString(request + "/" + (typings++))), pos: Context.currentPos()}], Context.currentPos());
	}

	/**
		Drops the saved text when this request has another form of the runtime. An edit can change the form
		without changing the build key: the program starts to use a thread.
	**/
	public static function useForm(form:String):Void {
		if (savedForm != form)
			entries = [];
		savedForm = form;
	}

	/**
		End of `onCompileStart`, before any unit is lowered: decides from their reads which entries still
		hold (rules 3 and 4; `verdicts` and `reusable` add the others). `answer` is `RustCompiler.answerFact`;
		the next two tell whether a saved crossing use or owned array exists in this request. `plannedFiles`
		lists the file of every class and enum this request may print, one entry per declaration.
	**/
	public static function plan(answer:(FactQuery, String) -> Null<String>, knowsCrossingUse:String->Bool, knowsOwnedArray:String->Bool,
			plannedFiles:Array<String>):Void {
		if (!enabled || !entries.keys().hasNext())
			return;
		var seen:Map<String, Bool> = [];
		for (file in plannedFiles) {
			if (seen.exists(file))
				sharedFiles.set(file, true);
			seen.set(file, true);
		}
		FactReadLog.pause();
		EffectLedger.warningsQuiet = true;
		var units = [for (unit in entries.keys()) unit];
		units.sort(compare);
		for (unit in units)
			planned.set(unit, verdict(entries.get(unit), answer, knowsCrossingUse, knowsOwnedArray));
		EffectLedger.warningsQuiet = false;
		FactReadLog.resume();
	}

	static function verdict(entry:CachedUnit, answer:(FactQuery, String) -> Null<String>, knowsCrossingUse:String->Bool,
			knowsOwnedArray:String->Bool):String {
		var questions = [for (question in entry.reads.keys()) question];
		questions.sort(compare);
		for (question in questions) {
			var tab = question.indexOf("\t");
			var query:FactQuery = cast question.substr(0, tab);
			if (query == OutputFile)
				continue;
			var started = reflaxe.rust.CompilePhaseTimes.start();
			var now = answer(query, question.substr(tab + 1));
			reflaxe.rust.CompilePhaseTimes.add("incremental plan: " + query, started);
			var saved = entry.reads.get(question);
			if (now == null)
				return "read has no answer: " + readable(question);
			if (now != saved)
				return "read changed: " + readable(question) + " was `" + saved + "`, now `" + now + "`";
		}
		var uses = entry.effects.counts.get(CrossingUse);
		if (uses != null)
			for (use in uses.keys())
				if (!knowsCrossingUse(use))
					return "unknown crossing use: " + readable(use);
		var arrays = entry.effects.counts.get(OwnedArray);
		if (arrays != null)
			for (array in arrays.keys())
				if (!knowsOwnedArray(array))
					return "unknown owned array: " + array;
		return "reusable";
	}

	/**
		Called before a class or enum is lowered: its entry when the unit can be reused in this request, else
		null. Reuse needs every rule: the plan found the reads unchanged, the type carries the entry's typing
		mark, it is not the main class, and no other declaration of this request maps to its file.
	**/
	public static function reusable(unit:String, type:BaseType, isMain:Bool):Null<CachedUnit> {
		if (!reusing || isMain)
			return null;
		var entry = entries.get(unit);
		if (entry == null || planned.get(unit) != "reusable" || sharedFiles.exists(entry.outputFile))
			return null;
		var token = markOf(type);
		if (token == null || token != entry.token)
			return null;
		reused.set(unit, true);
		reusedAny = true;
		return entry;
	}

	/** The entry of a unit reused in this request, or null. **/
	public static function reusedEntry(unit:String):Null<CachedUnit> {
		return reused.exists(unit) ? entries.get(unit) : null;
	}

	/**
		Called by the output iterator for each printed unit. `type` is the typed class or enum; `shared` is
		true when other units print into `file` too.
	**/
	public static function notePrinted(unit:String, file:String, text:String, type:BaseType, shared:Bool):Void {
		if (enabled)
			printed.set(unit, {file: file, text: text, type: type, shared: shared});
	}

	/**
		The verdict of every unit printed in this request: `reused`, `reusable`, `shared file`, `main`,
		`not tracked`, `no entry`, `re-typed`, or the plan's reason. Decided once, against the entries as they were before
		`commit` replaced them; the log is written before `commit`.
	**/
	static function verdicts():Map<String, String> {
		if (decided != null)
			return decided;
		var result:Map<String, String> = [];
		for (unit => info in printed) {
			if (reused.exists(unit)) {
				result.set(unit, "reused");
				continue;
			}
			var entry = entries.get(unit);
			var token = markOf(info.type);
			result.set(unit, if (info.shared) "shared file" else if (EffectLedger.unitHas(unit, Main)) "main" else if (token == null) "not tracked" else
				if (entry == null) "no entry" else if (token != entry.token) "re-typed" else planned.get(unit));
		}
		decided = result;
		return result;
	}

	/**
		Start of `onOutputComplete`, reached only when every unit was generated: under the check define,
		compares each entry that held with this request's unit. Then stores an entry for every printed unit
		that may be cached, with its type's typing token, and drops every other entry.
	**/
	public static function commit():Void {
		if (!enabled)
			return;
		var verdictByUnit = verdicts();
		var units = [for (unit in printed.keys()) unit];
		units.sort(compare);
		var kept:Map<String, CachedUnit> = [];
		var tamper = Context.defined("reflaxe_rust_incremental_check_tamper");
		for (unit in units) {
			var verdict = verdictByUnit.get(unit);
			if (verdict == "shared file" || verdict == "main" || verdict == "not tracked")
				continue;
			if (verdict == "reused") {
				// Nothing about it changed, so its entry stays as it was.
				kept.set(unit, entries.get(unit));
				continue;
			}
			var info = printed.get(unit);
			var fresh:CachedUnit = {
				outputFile: info.file,
				text: info.text,
				effects: EffectLedger.unitEffectsCopy(unit),
				reads: FactReadLog.unitReadsCopy(unit),
				token: markOf(info.type)
			};
			if (checking && verdict == "reusable") {
				if (tamper) {
					entries.get(unit).text += "// tampered\n";
					tamper = false;
				}
				compareEntries(unit, entries.get(unit), fresh);
			}
			kept.set(unit, fresh);
		}
		entries = kept;
		StartupCaches.commit();
	}

	/** The typing token the build hook put on `type`, or null (`AnalysisCache`). **/
	public static inline function tokenOf(type:BaseType):Null<String>
		return markOf(type);

	/** The typing token the build hook put on `type`, or null. **/
	static function markOf(type:BaseType):Null<String> {
		for (entry in type.meta.extract(mark))
			if (entry.params != null && entry.params.length == 1)
				switch entry.params[0].expr {
					case EConst(CString(token, _)):
						return token;
					default:
				}
		return null;
	}

	static function compareEntries(unit:String, cached:CachedUnit, fresh:CachedUnit):Void {
		var before = describe(cached);
		var after = describe(fresh);
		for (i in 0...(before.length > after.length ? before.length : after.length)) {
			var old = i < before.length ? before[i] : "(nothing)";
			var now = i < after.length ? after[i] : "(nothing)";
			if (old != now) {
				// The cache produced a wrong entry, so none of it can be trusted by the next request.
				entries = [];
				StartupCaches.forget();
				Context.error("internal compiler error: incremental check: the cached entry of `" + unit + "` differs from what this request generated: `"
					+ shorten(old) + "` was cached, `" + shorten(now) + "` was generated; please report this", Context.currentPos());
			}
		}
	}

	/** An entry as comparable lines: file, text, reads, counts, values, then warnings in order. **/
	static function describe(entry:CachedUnit):Array<String> {
		var lines = ["output-file\t" + entry.outputFile];
		var textLines = entry.text.split("\n");
		for (i in 0...textLines.length)
			lines.push("text line " + (i + 1) + "\t" + textLines[i]);
		lines = lines.concat(sortedLines([for (question => answer in entry.reads) "read\t" + question + "\t" + answer]));
		var effectLines = [];
		for (kind => byKey in entry.effects.counts)
			for (key => count in byKey)
				effectLines.push("count\t" + kind + "\t" + key + "\t" + count);
		for (kind => byKey in entry.effects.values)
			for (key => value in byKey)
				effectLines.push("value\t" + kind + "\t" + key + "\t" + value);
		lines = lines.concat(sortedLines(effectLines));
		for (warning in entry.effects.warnings)
			lines.push("warning\t" + (warning.printed ? "print" : "lower") + "\t" + warning.message + "\t" + warning.file + ":" + warning.min + "-"
				+ warning.max + "\t" + (warning.once == null ? "" : warning.once));
		return lines;
	}

	/** `incremental_log.txt`: one sorted `unit<TAB>verdict` line per unit printed in this request. **/
	public static function dump():String {
		var lines = [for (unit => verdict in verdicts()) unit + "\t" + verdict].concat(StartupCaches.logLines());
		return sortedLines(lines).join("\n") + (lines.length == 0 ? "" : "\n");
	}

	static function currentBuildKey():String {
		var defines = Context.getDefines();
		var named = [];
		for (name in defines.keys())
			if (ignoredDefines.indexOf(name) < 0 && !StringTools.startsWith(name, "display"))
				named.push(name + "=" + defines.get(name));
		named.sort(compare);
		var configuration = Compiler.getConfiguration();
		var args = [];
		var i = 0;
		while (i < configuration.args.length) {
			var arg = configuration.args[i];
			var hasValue = i + 1 < configuration.args.length;
			// A display request (an editor asking for completion) types files but writes nothing; its
			// position must not empty the cache.
			if ((arg == "--display" && hasValue)
				|| ((arg == "-D" || arg == "--define") && hasValue && ignoredDefines.indexOf(defineName(configuration.args[i + 1])) >= 0)) {
				i += 2;
				continue;
			}
			args.push(arg);
			i++;
		}
		return [
			Std.string(configuration.version),
			Sys.getCwd(),
			args.join("\n"),
			Context.getClassPath().join("\n"),
			named.join("\n"),
			compilerFingerprint()
		].join("\n--\n");
	}

	static function defineName(define:String):String {
		var equals = define.indexOf("=");
		return equals < 0 ? define : define.substr(0, equals);
	}

	/**
		Path, size and modification time of every `.hx` file in the folders holding reflaxe.rust
		(`reflaxe/rust`) and Reflaxe (`reflaxe`), as a digest. The two are the same folder in a release
		package and separate in a source checkout (`vendor/reflaxe`).
	**/
	static function compilerFingerprint():String {
		var roots = [];
		for (anchor in ["reflaxe/rust/CompilerInit.hx", "reflaxe/ReflectCompiler.hx"]) {
			var file = try Context.resolvePath(anchor) catch (error:haxe.Exception) null;
			if (file == null)
				continue;
			var root = Path.directory(Path.directory(file));
			if (StringTools.endsWith(anchor, "ReflectCompiler.hx"))
				root = Path.directory(file);
			root = Path.normalize(FileSystem.absolutePath(root));
			if (roots.indexOf(root) < 0)
				roots.push(root);
		}
		var lines = [];
		function walk(folder:String):Void {
			for (name in FileSystem.readDirectory(folder)) {
				var path = folder + "/" + name;
				if (FileSystem.isDirectory(path))
					walk(path);
				else if (StringTools.endsWith(name, ".hx")) {
					var stat = FileSystem.stat(path);
					lines.push(path + "\t" + stat.size + "\t" + stat.mtime.getTime());
				}
			}
		}
		for (root in roots)
			walk(root);
		lines.sort(compare);
		return roots.join("\n") + "\n" + Md5.encode(lines.join("\n"));
	}

	static function readable(text:String):String {
		return StringTools.replace(StringTools.replace(text, "\t", " "), "\u0000", "|");
	}

	static function shorten(text:String):String {
		var shown = readable(text);
		return shown.length > 300 ? shown.substr(0, 300) + "..." : shown;
	}

	static function sortedLines(lines:Array<String>):Array<String> {
		lines.sort(compare);
		return lines;
	}

	static inline function compare(a:String, b:String):Int {
		return a < b ? -1 : (a > b ? 1 : 0);
	}
}
#end
