package reflaxe.rust;

import haxe.io.Bytes;
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import sys.FileSystem;
import sys.io.File;

/** Exact UTF-8 byte range corresponding to one Haxe compiler position. */
typedef RustUtf8ByteRange = {
	var startByte:Int;
	var endByte:Int;
}

/**
	Converts Haxe source-character offsets to the UTF-8 byte coordinates used by reports.

	Why
	- `Context.getPosInfos()` exposes offsets in Haxe source-string coordinates. Those coordinates
	  differ from UTF-8 bytes as soon as text before or inside a span contains a multibyte character.
	- Runtime plans and Rust source maps promise byte ranges, while `Context.makePosition()` expects the
	  original Haxe coordinates. Passing either representation to the other API silently misattributes
	  diagnostics.

	What
	- Resolves a source file without exposing its absolute path, caches its immutable text and the
	  filesystem/classpath facts used to find it for the current compilation, and converts in both
	  directions at validated character boundaries.
	- `utf8ByteRange` is used for report/source-map storage; `haxePosition` converts a stored byte range
	  back before asking Haxe to display a diagnostic.

	How
	- Each source gets two tables, built once on first use: the character offset where each line starts,
	  and (only for text that is not pure ASCII) the UTF-8 byte offset of every character offset. In
	  ASCII text both offsets are equal, so most sources need no byte table. Conversions are then table
	  reads and binary searches. Rebuilding prefixes per query (the first implementation) made position
	  mapping grow with the square of file size and dominated generation time for large programs.
	- The byte table follows Haxe's own string-index semantics (eval strings index code points) and is
	  checked against `Bytes.ofString` for the whole text. If they ever disagree, the index measures each
	  prefix with `Bytes.ofString` instead; that path is defensive and not reachable with UTF-8 sources.
	- `reset` is called at compilation start to prevent compile-server state from retaining stale file
	  contents. Standalone analyzers may call it before beginning a new complete collection.
**/
class RustSourcePosition {
	static var sources:Map<String, RustSourcePositionIndex> = [];
	static var realSourceByStablePath:Map<String, String> = [];
	/**
		Remembered private ranges by `positionKey`. A range's display location stays `null` until a
		diagnostic asks for it: a large program remembers tens of thousands of ranges and reports few.
	**/
	static var displayLocationByStableRange:Map<String, Null<RustRememberedDisplayLocation>> = [];

	/*
		Path-fact caches.

		Why
		- Every exact source location asks the same few questions: is this path a regular file, what is its
		  real (symlink-free) path, what does Haxe's classpath resolve this name to, and which canonical
		  roots can make it relative. A hello-world compile asked them hundreds of thousands of times; each
		  answer cost `realpath`/`stat` system calls plus interpreted path normalization (about a third of
		  cold compile time before these caches existed).

		What
		- The caches below hold only pure answers to those questions, keyed by their exact input. The live
		  `realSourceByStablePath` lookup and its registration side effect are still consulted on every
		  call, so lookup order and results are identical to the uncached code.
		- The answers depend on the working directory and the classpath. `syncPathEnvironment()` compares
		  both with the values the caches were filled under and clears every path-fact cache when either
		  changed (for example a macro adding a classpath between after-typing rounds). The source tree
		  itself is assumed not to change during one compilation.
		- The compiler's own macros add classpaths only at startup, and user macros run while Haxe is typing,
		  so the compiler calls `freezePathEnvironment()` when generation starts. The comparison then runs
		  once instead of on every lookup (it was the largest single cost in a large program's generation
		  profile). If a late build macro still added a classpath, only the report spelling of that file's
		  path could change. `reset()` lifts the freeze, so standalone analyzers keep the per-call check.

		How
		- `MISSING` records a negative answer; real paths are never empty.
		- `reset()` clears everything at the start of each compilation (it runs in the `RustCompiler`
		  constructor, once per compile-server request).
	*/

	/** `path` -> `FileSystem.fullPath(path)` when it is an existing regular file, else `MISSING`. */
	static var regularFileRealPathByPath:Map<String, String> = [];

	/** Haxe position file -> resolved real source file (cwd join, then classpath), else `MISSING`. */
	static var unrememberedSourceByRawFile:Map<String, String> = [];

	/** Raw directory -> canonical `/`-separated real directory, else `MISSING`. */
	static var canonicalDirectoryByRaw:Map<String, String> = [];

	/** Canonical working directory and classpath roots, in lookup order; `null` until computed. */
	static var sourceRoots:Null<Array<RustSourceRoot>> = null;

	/** Working directory the path-fact caches were filled under; `null` until the first sync. */
	static var cachedCwd:Null<String> = null;

	/** Copy of `Context.getClassPath()` the path-fact caches were filled under. */
	static var cachedClassPath:Array<String> = [];

	/** Increments whenever the path-fact caches are cleared, so dependent caches elsewhere can follow. */
	static var pathEnvironmentGeneration = 0;

	/** Set by `freezePathEnvironment()` after typing; `syncPathEnvironment()` then trusts the cache. */
	static var pathEnvironmentFrozen = false;

	/** Cache marker for "no such regular file/directory"; real paths are never empty. */
	static inline final MISSING = "";

	/** Clears cached source text and path facts at the start of a compilation-server request. */
	public static function reset():Void {
		sources = [];
		realSourceByStablePath = [];
		displayLocationByStableRange = [];
		clearPathFacts();
		cachedCwd = null;
		cachedClassPath = [];
		pathEnvironmentFrozen = false;
	}

	/**
		Records the final working directory and classpath, then skips the per-lookup comparison until
		`reset()`. Call it only after typing has finished, when the classpath is expected to be final.
	**/
	public static function freezePathEnvironment():Void {
		pathEnvironmentFrozen = false;
		syncPathEnvironment();
		pathEnvironmentFrozen = true;
	}

	/**
		Returns a number that changes whenever cached path facts are invalidated.

		Callers that cache their own path answers (for example `RustCompiler.canonicalizePosFile`) compare
		it with the value they saw when filling their cache and clear the cache when it differs.
	**/
	public static function pathFactsGeneration():Int {
		syncPathEnvironment();
		return pathEnvironmentGeneration;
	}

	static function clearPathFacts():Void {
		regularFileRealPathByPath = [];
		unrememberedSourceByRawFile = [];
		canonicalDirectoryByRaw = [];
		sourceRoots = null;
		pathEnvironmentGeneration++;
	}

	/** Clears the path-fact caches if the working directory or classpath changed since they were filled. */
	static function syncPathEnvironment():Void {
		if (pathEnvironmentFrozen)
			return;
		var cwd = Sys.getCwd();
		#if macro
		var classPath = Context.getClassPath();
		#else
		var classPath:Array<String> = [];
		#end
		var same = cwd == cachedCwd && classPath.length == cachedClassPath.length;
		if (same)
			for (index in 0...classPath.length)
				if (classPath[index] != cachedClassPath[index]) {
					same = false;
					break;
				}
		if (same)
			return;
		clearPathFacts();
		cachedCwd = cwd;
		cachedClassPath = classPath.copy();
	}

	/**
		Creates a private report path while retaining a compiler-only route back to the real file.

		Why / What / How
		- Haxe may report an absolute file when the project uses an absolute classpath. Serializing that
		  spelling would leak a machine-local checkout path, but inventing an unrelated path prevents a
		  later diagnostic from recovering the exact line and column.
		- Prefer the real project-relative or classpath-relative spelling. If neither can be proven, use a
		  deterministic `classpath/...` name and remember its real target only in this compilation.
		- The private map is reset between compile-server requests and is never written to generated files.
	**/
	public static function stableSourcePath(rawFile:String, modulePath:String):Null<String> {
		var resolved = resolveSource(rawFile);
		if (resolved == null)
			return null;
		for (root in currentSourceRoots()) {
			var prefix = root.prefix;
			if (StringTools.startsWith(resolved, prefix)) {
				var relative = resolved.substr(prefix.length).split("\\").join("/");
				// A real classpath-relative spelling lets Haxe reconnect the private report range to
				// its already loaded source and print the exact line/columns. Add a synthetic prefix
				// only when that spelling resolves to a different file (for example a shadowed path).
				var stable = relative;
				if (root.external && resolveSource(relative) != resolved)
					stable = "classpath/" + relative;
				if (isSafeRelative(stable)) {
					registerStableSource(stable, resolved);
					return stable;
				}
			}
		}

		var sourceName = Path.withoutDirectory(resolved);
		if (sourceName == null || sourceName.length == 0)
			sourceName = "Source.hx";
		var segments = modulePath == null ? [] : modulePath.split(".");
		if (segments.length > 0)
			segments.pop();
		segments.unshift("classpath");
		segments.push(sourceName);
		var stable = segments.join("/");
		if (!isSafeRelative(stable))
			return null;
		registerStableSource(stable, resolved);
		return stable;
	}

	/** Converts a validated Haxe source-string range into its exact UTF-8 byte range. */
	public static function utf8ByteRange(rawFile:String, start:Int, end:Int):Null<RustUtf8ByteRange> {
		var index = sourceIndex(rawFile);
		if (index == null)
			return null;
		return index.byteRange(start, end);
	}

	/**
		Keeps Haxe's exact display range beside one private serialized byte range.

		Why / What / How
		- Rebuilding a position from a short classpath-relative name loses Haxe's internal link to an
		  externally loaded source file, so the later error can lose its line and character range.
		- Convert the already-validated private UTF-8 range back through this helper's own source index, then
		  retain only the one-based line and character numbers. No original machine path is stored in this
		  location record or written to an artifact.
		- The conversion runs when `inlineDiagnosticPrefix` first asks for the range, not here: it costs about
		  15 microseconds in the macro interpreter, and only a range named by a diagnostic needs it. Source
		  text and private identities do not change within one compilation (`registerStableSource` refuses a
		  second file for one identity), so the later conversion gives the same answer.
		- `inlineDiagnosticPrefix` uses the saved range only when the private path is not a real project file
		  that Haxe's classic formatter can read directly.
	**/
	public static function rememberHaxePosition(stableFile:String, startByte:Int, endByte:Int):Void {
		if (!isSafeRelative(stableFile) || startByte < 0 || endByte < startByte)
			throw "Remembered Haxe positions require a private path and valid byte range";
		var key = positionKey(stableFile, startByte, endByte);
		if (displayLocationByStableRange.exists(key))
			return;
		if (sourceIndex(stableFile) == null)
			throw "Remembered Haxe position source could not be resolved";
		displayLocationByStableRange.set(key, null);
	}

	/** Converts a stored UTF-8 byte range back into the coordinates required by Haxe diagnostics. */
	public static function haxePosition(rawFile:String, startByte:Int, endByte:Int):Null<Position> {
		var resolved = resolveSource(rawFile);
		if (resolved == null)
			return null;
		var index = sourceIndex(resolved);
		if (index == null)
			return null;
		var start = index.characterOffset(startByte);
		var end = index.characterOffset(endByte);
		if (start == null || end == null)
			return null;
		return Context.makePosition({file: rawFile, min: start, max: end});
	}

	/**
		Returns a private file/line prefix when Haxe cannot format the private path itself.

		Why / What / How
		- Haxe 4.3.7 has no public API for aliasing an already loaded external source file under a private
		  display name. A fresh position keeps the safe name and exact offsets, but the classic formatter
		  omits its file/line prefix when that name is not a real file under the working directory.
		- For that external-classpath case only, return the private path plus the one-based range captured
		  from the original position. Callers prepend it to the diagnostic text while still passing Haxe the
		  safe synthetic position for machine-readable consumers.
		- Project-relative files return `null` because Haxe already formats them normally.
	**/
	public static function inlineDiagnosticPrefix(stableFile:String, startByte:Int, endByte:Int):Null<String> {
		var resolved = realSourceByStablePath.get(stableFile);
		if (resolved == null)
			return null;
		var localCandidate = Path.normalize(Path.join([Sys.getCwd(), stableFile]));
		if (FileSystem.exists(localCandidate)
			&& !FileSystem.isDirectory(localCandidate)
			&& FileSystem.fullPath(localCandidate).split("\\").join("/") == resolved)
			return null;
		var key = positionKey(stableFile, startByte, endByte);
		if (!displayLocationByStableRange.exists(key))
			return null;
		var location = displayLocationByStableRange.get(key);
		if (location == null) {
			var index = sourceIndex(stableFile);
			if (index == null)
				return null;
			location = index.displayLocation(startByte, endByte);
			displayLocationByStableRange.set(key, location);
		}
		if (location.startLine == location.endLine) {
			var label = location.startColumn == location.endColumn ? "character " + location.startColumn : "characters " + location.startColumn + "-"
				+ location.endColumn;
			return stableFile + ":" + location.startLine + ": " + label;
		}
		return stableFile + ": lines " + location.startLine + "-" + location.endLine;
	}

	/**
		Creates an honest Haxe fallback position for a private external source identity.

		Why / What / How
		- Haxe 4.3.7 cannot attach a newly created private filename to the line table of a source that was
		  loaded through a different absolute filename. Passing the private byte offsets would therefore
		  print a false line-one location, while passing the original position would expose the machine path.
		- Mark the outer Haxe position as unknown in that narrow case. The diagnostic text still starts with
		  the exact private file/line/column returned by `inlineDiagnosticPrefix`.
		- The safe filename remains on the position for structured consumers, but `-1` tells Haxe's classic
		  formatter not to invent line and column data.
	**/
	public static function privateUnknownPosition(stableFile:String):Position {
		if (!isSafeRelative(stableFile))
			throw "Private diagnostic fallback requires a safe relative source identity";
		return Context.makePosition({file: stableFile, min: -1, max: -1});
	}

	static function sourceIndex(rawFile:String):Null<RustSourcePositionIndex> {
		var resolved = resolveSource(rawFile);
		if (resolved == null)
			return null;
		var existing = sources.get(resolved);
		if (existing != null)
			return existing;
		var index = new RustSourcePositionIndex(File.getContent(resolved));
		sources.set(resolved, index);
		return index;
	}

	static function resolveSource(rawFile:String):Null<String> {
		if (rawFile == null || rawFile.length == 0)
			return null;
		syncPathEnvironment();
		// The remembered map grows during compilation, so it is consulted live on every call.
		// Most positions carry no backslash; skip the split/join copy for them (haxe_rust-sz3l).
		var remembered = realSourceByStablePath.get(rawFile.indexOf("\\") < 0 ? rawFile : rawFile.split("\\").join("/"));
		if (remembered != null && regularFileRealPath(remembered) != null)
			return remembered;
		var cached = unrememberedSourceByRawFile.get(rawFile);
		if (cached != null)
			return cached == MISSING ? null : cached;
		var found = resolveUnremembered(rawFile);
		unrememberedSourceByRawFile.set(rawFile, found == null ? MISSING : found);
		return found;
	}

	/** Resolves a Haxe position file through the working directory, then the classpath. */
	static function resolveUnremembered(rawFile:String):Null<String> {
		var candidate = Path.isAbsolute(rawFile) ? rawFile : Path.join([Sys.getCwd(), rawFile]);
		var real = regularFileRealPath(Path.normalize(candidate));
		if (real != null)
			return real;
		#if macro
		try {
			var resolved = Context.resolvePath(rawFile);
			if (resolved != null && resolved.length > 0)
				return regularFileRealPath(resolved);
		} catch (_:haxe.Exception) {}
		#end
		return null;
	}

	/** Returns `FileSystem.fullPath(path)` when `path` is an existing regular file, otherwise `null`. */
	static function regularFileRealPath(path:String):Null<String> {
		var cached = regularFileRealPathByPath.get(path);
		if (cached != null)
			return cached == MISSING ? null : cached;
		var real = FileSystem.exists(path) && !FileSystem.isDirectory(path) ? FileSystem.fullPath(path) : null;
		regularFileRealPathByPath.set(path, real == null ? MISSING : real);
		return real;
	}

	/**
		Returns the canonical roots that can make a source path relative, computed once per path environment.

		The first root is the working directory (`external: false`); each distinct classpath root after it
		is `external: true` unless it is the working directory itself. Order and de-duplication match the
		original per-call computation exactly.
	**/
	static function currentSourceRoots():Array<RustSourceRoot> {
		syncPathEnvironment();
		var cached = sourceRoots;
		if (cached != null)
			return cached;
		// `syncPathEnvironment()` just recorded exactly these values.
		var cwdRaw = Sys.getCwd();
		var classPaths = cachedClassPath;
		var roots:Array<RustSourceRoot> = [];
		var cwd = canonicalDirectory(cwdRaw);
		if (cwd != null)
			roots.push({path: cwd, prefix: ensureTrailingSlash(cwd), external: false});
		for (classPath in classPaths) {
			if (classPath == null || classPath.length == 0)
				continue;
			var root = Path.isAbsolute(classPath) ? classPath : Path.join([cwdRaw, classPath]);
			var canonical = canonicalDirectory(root);
			if (canonical != null) {
				var alreadyKnown = false;
				for (known in roots)
					if (known.path == canonical) {
						alreadyKnown = true;
						break;
					}
				if (!alreadyKnown)
					roots.push({path: canonical, prefix: ensureTrailingSlash(canonical), external: cwd == null || canonical != cwd});
			}
		}
		sourceRoots = roots;
		return roots;
	}

	static function registerStableSource(stable:String, resolved:String):Void {
		var existing = realSourceByStablePath.get(stable);
		if (existing != null && existing != resolved)
			throw 'Private source identity `$stable` resolves to more than one source file';
		realSourceByStablePath.set(stable, resolved);
	}

	static inline function positionKey(stableFile:String, startByte:Int, endByte:Int):String {
		return stableFile + "\u0000" + startByte + "\u0000" + endByte;
	}

	static function canonicalDirectory(raw:String):Null<String> {
		if (raw == null || raw.length == 0)
			return null;
		var cached = canonicalDirectoryByRaw.get(raw);
		if (cached != null)
			return cached == MISSING ? null : cached;
		var normalized = Path.normalize(raw);
		var canonical = FileSystem.exists(normalized) && FileSystem.isDirectory(normalized) ? FileSystem.fullPath(normalized)
			.split("\\")
			.join("/") : null;
		canonicalDirectoryByRaw.set(raw, canonical == null ? MISSING : canonical);
		return canonical;
	}

	static inline function ensureTrailingSlash(path:String):String {
		return StringTools.endsWith(path, "/") ? path : path + "/";
	}

	/**
		Answers of `isSafeRelative`, which depends only on its input string. `reset()` deliberately leaves it
		filled: unlike the path-fact caches, it has no working-directory or classpath dependence.
	**/
	static final safeRelativeByPath:Map<String, Bool> = [];

	static function isSafeRelative(path:String):Bool {
		if (path == null)
			return false;
		var known = safeRelativeByPath.get(path);
		if (known != null)
			return known;
		var safe = isSafeRelativeUncached(path);
		safeRelativeByPath.set(path, safe);
		return safe;
	}

	static function isSafeRelativeUncached(path:String):Bool {
		if (path.length == 0 || Path.isAbsolute(path) || ~/^[A-Za-z]:/.match(path) || ~/[\x00-\x1f\x7f]/.match(path))
			return false;
		for (segment in path.split("/"))
			if (segment.length == 0 || segment == "." || segment == "..")
				return false;
		return true;
	}
}

/** A canonical directory that can make a source path relative, with its precomputed `/`-terminated prefix. */
private typedef RustSourceRoot = {
	var path:String;
	var prefix:String;
	var external:Bool;
}

private typedef RustRememberedDisplayLocation = {
	var startLine:Int;
	var startColumn:Int;
	var endLine:Int;
	var endColumn:Int;
}

private class RustSourcePositionIndex {
	final content:String;

	/** Set on first byte query: whether `asciiOnly`, `bytePrefix`, or direct measurement answers it. **/
	var byteModeKnown = false;

	/** Pure ASCII text: every character is one byte, so byte and character offsets are equal. **/
	var asciiOnly = false;

	/** UTF-8 byte offset of each character offset `0...content.length` (inclusive), for non-ASCII text. **/
	var bytePrefix:Null<Array<Int>> = null;

	/** Memoized direct measurements, used only when the byte table disagreed with `Bytes.ofString`. **/
	final measuredByteOffsets:Map<Int, Int> = [];

	/** Character offset where each line starts: 0, then after every `\r\n`, lone `\r`, or `\n`. **/
	var lineStarts:Null<Array<Int>> = null;

	public function new(content:String) {
		if (content == null)
			throw "Source-position index requires text";
		this.content = content;
	}

	public function byteRange(start:Int, end:Int):RustUtf8ByteRange {
		if (start < 0 || end < start || end > content.length)
			throw "Haxe source position exceeds the resolved source text";
		return {startByte: byteOffset(start), endByte: byteOffset(end)};
	}

	public function characterOffset(byteOffset:Int):Null<Int> {
		var totalBytes = this.byteOffset(content.length);
		if (byteOffset < 0 || byteOffset > totalBytes)
			return null;
		var low = 0;
		var high = content.length;
		while (low <= high) {
			var middle = (low + high) >> 1;
			var middleByte = this.byteOffset(middle);
			if (middleByte == byteOffset)
				return middle;
			if (middleByte < byteOffset)
				low = middle + 1;
			else
				high = middle - 1;
		}
		return null;
	}

	/** Returns one-based source line and character columns for a validated UTF-8 byte range. */
	public function displayLocation(startByte:Int, endByte:Int):RustRememberedDisplayLocation {
		var start = characterOffset(startByte);
		var end = characterOffset(endByte);
		if (start == null || end == null)
			throw "Display location must begin and end on UTF-8 character boundaries";
		var startPoint = displayPoint(start);
		var endPoint = displayPoint(end);
		return {
			startLine: startPoint.line,
			startColumn: startPoint.column,
			endLine: endPoint.line,
			endColumn: endPoint.column
		};
	}

	/**
		Line and column of `characterOffset`, counting the text before it the way splitting that prefix
		on `\r\n`, `\r`, or `\n` would: an offset between `\r` and `\n` starts a new line, because the
		prefix then ends with a lone `\r`.
	**/
	function displayPoint(characterOffset:Int):{line:Int, column:Int} {
		var starts = lineStartTable();
		if (characterOffset > 0 && characterOffset < content.length
			&& StringTools.fastCodeAt(content, characterOffset - 1) == "\r".code
			&& StringTools.fastCodeAt(content, characterOffset) == "\n".code)
			return {line: lineIndexAt(starts, characterOffset - 1) + 2, column: 1};
		var line = lineIndexAt(starts, characterOffset);
		return {line: line + 1, column: characterOffset - starts[line] + 1};
	}

	/** Index of the last line start at or before `characterOffset`. **/
	static function lineIndexAt(starts:Array<Int>, characterOffset:Int):Int {
		var low = 0;
		var high = starts.length - 1;
		while (low < high) {
			var middle = (low + high + 1) >> 1;
			if (starts[middle] <= characterOffset)
				low = middle;
			else
				high = middle - 1;
		}
		return low;
	}

	function lineStartTable():Array<Int> {
		if (lineStarts != null)
			return lineStarts;
		var starts = [0];
		var index = 0;
		var length = content.length;
		while (index < length) {
			var code = StringTools.fastCodeAt(content, index);
			if (code == "\r".code) {
				if (index + 1 < length && StringTools.fastCodeAt(content, index + 1) == "\n".code)
					index++;
				starts.push(index + 1);
			} else if (code == "\n".code) {
				starts.push(index + 1);
			}
			index++;
		}
		lineStarts = starts;
		return starts;
	}

	function byteOffset(characterOffset:Int):Int {
		if (!byteModeKnown)
			chooseByteMode();
		if (asciiOnly)
			return characterOffset;
		var table = bytePrefix;
		if (table != null)
			return table[characterOffset];
		var existing = measuredByteOffsets.get(characterOffset);
		if (existing != null)
			return existing;
		var measured = Bytes.ofString(content.substr(0, characterOffset)).length;
		measuredByteOffsets.set(characterOffset, measured);
		return measured;
	}

	function chooseByteMode():Void {
		byteModeKnown = true;
		var encodedLength = Bytes.ofString(content).length;
		// Every character is at least one byte, so equal lengths mean every character is one byte.
		if (encodedLength == content.length) {
			asciiOnly = true;
			return;
		}
		var table = [0];
		var total = 0;
		for (index in 0...content.length) {
			var code = StringTools.fastCodeAt(content, index);
			total += code < 0x80 ? 1 : (code < 0x800 ? 2 : (code < 0x10000 ? 3 : 4));
			table.push(total);
		}
		if (total == encodedLength)
			bytePrefix = table;
	}
}
