package reflaxe.rust.macros;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr.Constant;
import haxe.macro.Expr.ExprDef;
import haxe.macro.Type.ModuleType;
import reflaxe.rust.analyze.HaxeSourceSpelling;
import sys.FileSystem;
import sys.io.File;

/**
	Makes an unreferenced rustTest method an explicit Haxe compilation root.

	Why
	- The Rust backend can validate and wrap only modules Haxe has typed. Normal DCE never types an
	  otherwise unreachable test module, which historically forced applications to call a fake link method.
	- Retaining every file below an application classpath would defeat DCE and can type target-specific
	  modules that do not belong to the current build.

	What
	- Finds only source modules in the selected main class's source root whose code spells rustTest metadata.
	- Asks Haxe to type those candidate modules, then adds keep metadata only to fields whose typed metadata
	  actually contains rustTest. Loading the module can retain its public sibling fields according to Haxe's
	  normal DCE rules, just as the historical application-side link call did.

	How
	- Haxe's compiler configuration and classpath order identify the one application source root.
	- HaxeSourceSpelling masks comments and literals before the conservative candidate scan. Haxe's own
	  preprocessor evaluates each conditional branch before a candidate is loaded, so metadata below an
	  inactive target branch cannot wake a dormant module.
	- The typed field-level keep retains the test and its dependency graph. Unrelated modules remain subject to
	  ordinary DCE. Discovery runs only for rust_test_build, which `cargo hx test` supplies. No request state is
	  stored, so warm compiler-server builds rescan cleanly.
**/
class RustTestRootDiscovery {
	public static function init():Void {
		if (!Context.defined("rust_test_build"))
			return;
		var sourceRoot = mainSourceRoot();
		if (sourceRoot == null)
			return;
		var candidates = discoverCandidateModules(sourceRoot);
		if (candidates.length == 0)
			return;

		Context.onAfterTyping(retainTypedRustTestFields);
		Context.onAfterInitMacros(() -> {
			for (modulePath in candidates)
				Context.getModule(modulePath);
		});
	}

	static function mainSourceRoot():Null<String> {
		var configuration = Compiler.getConfiguration();
		if (configuration == null || configuration.mainClass == null)
			return null;
		var relativeParts = configuration.mainClass.pack.copy();
		relativeParts.push(configuration.mainClass.name + ".hx");
		var relativeFile = Path.join(relativeParts);
		var cwd = Sys.getCwd();
		for (classPath in Context.getClassPath()) {
			if (classPath == null)
				continue;
			// Haxe represents its implicit current-directory classpath as an empty entry.
			var root = classPath.length == 0 ? cwd : (Path.isAbsolute(classPath) ? classPath : Path.join([cwd, classPath]));
			root = canonicalDirectory(root);
			if (root == null)
				continue;
			if (FileSystem.exists(Path.join([root, relativeFile])))
				return root;
		}
		return null;
	}

	static function discoverCandidateModules(sourceRoot:String):Array<String> {
		var modules:Array<String> = [];
		var visited:Map<String, Bool> = [];

		function walk(directory:String, packageParts:Array<String>):Void {
			var canonical = canonicalDirectory(directory);
			if (canonical == null || !isWithinRoot(canonical, sourceRoot) || visited.exists(canonical))
				return;
			visited.set(canonical, true);
			var entries = FileSystem.readDirectory(canonical);
			entries.sort((left, right) -> left < right ? -1 : (left > right ? 1 : 0));
			for (entry in entries) {
				var fullPath = Path.join([canonical, entry]);
				if (FileSystem.isDirectory(fullPath)) {
					if (isModuleSegment(entry)) {
						var nestedPackage = packageParts.copy();
						nestedPackage.push(entry);
						walk(fullPath, nestedPackage);
					}
					continue;
				}
				if (!StringTools.endsWith(entry, ".hx") || entry == "import.hx")
					continue;
				var moduleName = entry.substr(0, entry.length - 3);
				if (!isModuleSegment(moduleName) || moduleName.indexOf(".") != -1)
					continue;
				var source = File.getContent(fullPath);
				if (!HaxeSourceSpelling.containsMetadata(source, "rustTest"))
					continue;
				if (!containsActiveMetadata(source, "rustTest", fullPath))
					continue;
				var moduleParts = packageParts.copy();
				moduleParts.push(moduleName);
				modules.push(moduleParts.join("."));
			}
		}

		walk(sourceRoot, []);
		modules.sort((left, right) -> left < right ? -1 : (left > right ? 1 : 0));
		return modules;
	}

	/**
		Checks metadata spelling only in branches enabled for this exact compiler request.

		Why
		- Reading raw source can see metadata below `#if js` during a Rust build. Loading that module would
		  then type otherwise dormant active declarations and can turn dead target-specific code into an error.

		What
		- Tracks nested `#if` / `#elseif` / `#else` / `#end` branches and removes inactive code from the
		  conservative spelling scan.

		How
		- The scanner mirrors the outer condition-token envelope from Haxe 4.3.7, including inline directives,
		  dotted define names, numeric suffixes, and parenthesized expressions. It passes each extracted condition
		  to `Context.parse`, whose preprocessor owns validation, define values, and comparison rules.
	**/
	static function containsActiveMetadata(source:String, metadataName:String, sourceFile:String):Bool {
		var code = HaxeSourceSpelling.maskCommentsAndLiterals(source);
		var activeCharacters:Array<String> = [];
		for (index in 0...code.length)
			activeCharacters.push(code.charAt(index) == "\n" ? "\n" : " ");
		var frames:Array<{parentActive:Bool, branchTaken:Bool, active:Bool}> = [];
		var currentActive = true;
		var index = 0;
		while (index < code.length) {
			var directive = preprocessorDirectiveAt(code, index);
			if (directive == null) {
				if (currentActive)
					activeCharacters[index] = code.charAt(index);
				index++;
			} else {
				var nextIndex = directive.end;
				var condition = "";
				if (directive.keyword == "if" || directive.keyword == "elseif") {
					var conditionStart = skipPreprocessorTrivia(source, directive.end);
					nextIndex = preprocessorConditionEnd(source, code, conditionStart, sourceFile);
					condition = source.substring(conditionStart, nextIndex);
				}
				switch (directive.keyword) {
					case "if":
						var selected = currentActive && evaluatePreprocessorCondition(condition, sourceFile, index);
						frames.push({parentActive: currentActive, branchTaken: selected, active: selected});
						currentActive = selected;
					case "elseif":
						if (frames.length == 0)
							Context.error("Unexpected #elseif while discovering @:rustTest roots", sourcePosition(sourceFile, index));
						var frame = frames[frames.length - 1];
						var selected = frame.parentActive
							&& !frame.branchTaken
							&& evaluatePreprocessorCondition(condition, sourceFile, index);
						frame.active = selected;
						frame.branchTaken = frame.branchTaken || selected;
						currentActive = selected;
					case "else":
						if (frames.length == 0)
							Context.error("Unexpected #else while discovering @:rustTest roots", sourcePosition(sourceFile, index));
						var frame = frames[frames.length - 1];
						var selected = frame.parentActive && !frame.branchTaken;
						frame.active = selected;
						frame.branchTaken = true;
						currentActive = selected;
					case "end":
						if (frames.length == 0)
							Context.error("Unexpected #end while discovering @:rustTest roots", sourcePosition(sourceFile, index));
						frames.pop();
						currentActive = frames.length == 0 ? true : frames[frames.length - 1].active;
					case _:
				}
				index = nextIndex;
			}
		}
		if (frames.length > 0)
			Context.error("Unclosed #if while discovering @:rustTest roots", sourcePosition(sourceFile, code.length));
		return HaxeSourceSpelling.containsMetadata(activeCharacters.join(""), metadataName);
	}

	static function preprocessorDirectiveAt(code:String, start:Int):Null<{keyword:String, end:Int}> {
		if (code.charAt(start) != "#")
			return null;
		var end = start + 1;
		while (end < code.length) {
			var characterCode = code.charCodeAt(end);
			if (characterCode < "a".code || characterCode > "z".code)
				break;
			end++;
		}
		var keyword = code.substring(start + 1, end);
		return switch (keyword) {
			case "if" | "elseif" | "else" | "end":
				{keyword: keyword, end: end};
			case _:
				null;
		};
	}

	/**
		Finds the end of one Haxe preprocessor condition without evaluating it.

		Haxe 4.3.7 accepts one literal or identifier, a unary form of that atom, or one parenthesized
		expression after `#if` and `#elseif`. The source scanner mirrors only that outer envelope. Haxe's
		own parser still validates and evaluates the complete extracted condition. Keep this envelope aligned
		with `src/syntax/grammar.mly` (`parse_macro_cond`) in the pinned Haxe release.
	**/
	static function preprocessorConditionEnd(source:String, code:String, start:Int, sourceFile:String):Int {
		var index = start;
		while (true) {
			if (StringTools.startsWith(source.substr(index), "++") || StringTools.startsWith(source.substr(index), "--")) {
				index += 2;
				index = skipPreprocessorTrivia(source, index);
				continue;
			}
			var unary = source.charAt(index);
			if (unary == "!" || unary == "~" || unary == "-") {
				index++;
				index = skipPreprocessorTrivia(source, index);
				continue;
			}
			break;
		}

		var first = source.charAt(index);
		if (first == "(") {
			var depth = 0;
			var cursor = index;
			while (cursor < code.length) {
				var character = code.charAt(cursor);
				if (character == "(")
					depth++;
				else if (character == ")") {
					depth--;
					if (depth == 0)
						return cursor + 1;
				}
				cursor++;
			}
			Context.error("Unclosed parenthesized #if condition while discovering @:rustTest roots", sourcePosition(sourceFile, start));
		}
		if (first == "\"" || first == "'")
			return quotedTokenEnd(source, index, first, sourceFile);
		var firstCode = first.charCodeAt(0);
		if (first == "." || (firstCode >= "0".code && firstCode <= "9".code))
			return numericTokenEnd(source, index, sourceFile);
		if (isConditionIdentifierStart(first)) {
			var cursor = index + 1;
			while (cursor < source.length && isConditionIdentifierPart(source.charAt(cursor)))
				cursor++;
			while (source.charAt(cursor) == "." && isConditionIdentifierStart(source.charAt(cursor + 1))) {
				cursor += 2;
				while (cursor < source.length && isConditionIdentifierPart(source.charAt(cursor)))
					cursor++;
			}
			return cursor;
		}
		Context.error("Missing or unsupported #if condition while discovering @:rustTest roots", sourcePosition(sourceFile, start));
		return start;
	}

	static function skipPreprocessorTrivia(source:String, start:Int):Int {
		var index = start;
		while (index < source.length) {
			var character = source.charAt(index);
			var next = index + 1 < source.length ? source.charAt(index + 1) : "";
			if (character == " " || character == "\t" || character == "\r" || character == "\n") {
				index++;
				continue;
			}
			if (character == "/" && next == "/") {
				index += 2;
				while (index < source.length && source.charAt(index) != "\n")
					index++;
				continue;
			}
			if (character == "/" && next == "*") {
				index += 2;
				while (index + 1 < source.length && !(source.charAt(index) == "*" && source.charAt(index + 1) == "/"))
					index++;
				if (index + 1 < source.length)
					index += 2;
				continue;
			}
			break;
		}
		return index;
	}

	static function quotedTokenEnd(source:String, start:Int, quote:String, sourceFile:String):Int {
		var index = start + 1;
		var escaped = false;
		while (index < source.length) {
			var character = source.charAt(index);
			if (escaped)
				escaped = false;
			else if (character == "\\")
				escaped = true;
			else if (character == quote)
				return index + 1;
			index++;
		}
		Context.error("Unclosed string in #if condition while discovering @:rustTest roots", sourcePosition(sourceFile, start));
		return start;
	}

	static function numericTokenEnd(source:String, start:Int, sourceFile:String):Int {
		// These alternatives mirror the longest-match number rules in Haxe 4.3.7
		// `src/syntax/lexer.ml`. Keeping token ownership here lets an inline branch body start
		// immediately after a numeric condition while Context.parse remains the semantic authority.
		var remaining = source.substr(start);
		var decimalInteger = "(?:[1-9](?:_?[0-9])*|0)";
		var decimalDigits = "[0-9](?:_?[0-9])*";
		var integerSuffix = "_?[iu](?:" + decimalInteger + ")+";
		var floatSuffix = "_?f(?:" + decimalInteger + ")+";
		var alternatives = [
			"0x[0-9a-fA-F](?:_?[0-9a-fA-F])*(?:" + integerSuffix + ")?",
			decimalInteger + "\\." + decimalDigits + "(?:" + floatSuffix + ")?",
			"\\." + decimalDigits + "(?:" + floatSuffix + ")?",
			decimalInteger + "[eE][+-]?" + decimalDigits + "(?:" + floatSuffix + ")?",
			decimalInteger + "\\.[0-9]*[eE][+-]?" + decimalDigits + "(?:" + floatSuffix + ")?",
			decimalInteger + "(?:" + floatSuffix + ")",
			decimalInteger + "(?:" + integerSuffix + ")",
			decimalInteger
		];
		var longest = 0;
		for (alternative in alternatives) {
			var pattern = new EReg("^(?:" + alternative + ")", "");
			if (pattern.match(remaining)) {
				var length = pattern.matched(0).length;
				if (length > longest)
					longest = length;
			}
		}
		if (longest == 0)
			Context.error("Invalid numeric #if condition while discovering @:rustTest roots", sourcePosition(sourceFile, start));
		return start + longest;
	}

	static function isConditionIdentifierStart(character:String):Bool {
		if (character == null || character.length == 0)
			return false;
		var code = character.charCodeAt(0);
		return character == "_" || (code >= "a".code && code <= "z".code) || (code >= "A".code && code <= "Z".code);
	}

	static function isConditionIdentifierPart(character:String):Bool {
		return isConditionIdentifierStart(character) || isDecimalDigit(character);
	}

	static function isDecimalDigit(character:String):Bool {
		if (character == null || character.length == 0)
			return false;
		var code = character.charCodeAt(0);
		return code >= "0".code && code <= "9".code;
	}

	static function evaluatePreprocessorCondition(condition:String, sourceFile:String, sourceOffset:Int):Bool {
		var position = sourcePosition(sourceFile, sourceOffset);
		var expression = Context.parse('#if ${condition}\ntrue\n#else\nfalse\n#end', position);
		return switch (expression.expr) {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _:
				Context.error("Haxe preprocessor did not resolve a rustTest discovery condition", position);
				false;
		};
	}

	static function sourcePosition(sourceFile:String, sourceOffset:Int):haxe.macro.Expr.Position {
		return Context.makePosition({file: sourceFile, min: sourceOffset, max: sourceOffset});
	}

	static function retainTypedRustTestFields(types:Array<ModuleType>):Void {
		reflaxe.rust.TypedFieldBodies.checkTypedClasses(types);
		for (moduleType in types) {
			switch (moduleType) {
				case TClassDecl(classRef):
					var classType = classRef.get();
					if (classType == null || classType.isExtern)
						continue;
					for (field in classType.statics.get()) {
						if (hasMetadata(field.meta, "rustTest") && !hasMetadata(field.meta, "keep"))
							field.meta.add(":keep", [], field.pos);
					}
				case _:
			}
		}
	}

	static function hasMetadata(metadata:haxe.macro.Type.MetaAccess, expected:String):Bool {
		if (metadata == null)
			return false;
		for (entry in metadata.get()) {
			var name = entry.name;
			while (StringTools.startsWith(name, ":"))
				name = name.substr(1);
			if (name == expected)
				return true;
		}
		return false;
	}

	static function canonicalDirectory(path:String):Null<String> {
		try {
			var fullPath = FileSystem.fullPath(path);
			return FileSystem.exists(fullPath) && FileSystem.isDirectory(fullPath) ? Path.normalize(fullPath) : null;
		} catch (_:Dynamic) {
			// The macro-host filesystem API can throw legacy untyped payloads. Nothing crosses this
			// boundary: every failure becomes the typed absence of a usable source directory.
			return null;
		}
	}

	static function isWithinRoot(path:String, sourceRoot:String):Bool {
		if (path == sourceRoot)
			return true;
		var separator = StringTools.endsWith(sourceRoot, "/") ? "" : "/";
		return StringTools.startsWith(path, sourceRoot + separator);
	}

	static function isModuleSegment(value:String):Bool {
		if (value == null || value.length == 0)
			return false;
		for (index in 0...value.length) {
			var character = value.charAt(index);
			var code = character.charCodeAt(0);
			var valid = (code >= "a".code && code <= "z".code)
				|| (code >= "A".code && code <= "Z".code)
				|| character == "_"
				|| (index > 0 && code >= "0".code && code <= "9".code);
			if (!valid)
				return false;
		}
		return true;
	}
}
#end
