package reflaxe.rust.analyze;

/**
	Shared lexical boundary for conservative Haxe source discovery.

	Why
	- Some pre-typing policies must find candidate modules before Haxe has a typed tree. Comments and
	  literal payloads are not code and must not make an otherwise dormant module load.
	- Duplicating comment/string masking across those policies invites subtle drift around interpolation,
	  regex literals, and escapes.

	What
	- Masks comments and literal payloads while preserving code positions and interpolation expressions.
	- Recognizes one exact metadata identifier in the remaining source spelling.

	How
	- This class is only a conservative candidate filter. Callers must ask Haxe to parse/type candidates
	  and use typed metadata or typed paths as the final authority.
	- Masked bytes become spaces and newlines remain newlines, so later scanners can retain source offsets.
**/
class HaxeSourceSpelling {
	public static function containsMetadata(source:String, metadataName:String):Bool {
		if (source == null || source.length == 0 || metadataName == null || metadataName.length == 0)
			return false;
		var code = maskCommentsAndLiterals(source);
		var index = 0;
		while (index < code.length) {
			if (code.charAt(index) != "@") {
				index++;
				continue;
			}
			index = skipWhitespace(code, index + 1);
			if (index >= code.length || code.charAt(index) != ":")
				continue;
			index = skipWhitespace(code, index + 1);
			var end = index;
			while (end < code.length && isIdentifierChar(code.charAt(end)))
				end++;
			if (code.substring(index, end) == metadataName)
				return true;
			index = end > index ? end : index + 1;
		}
		return false;
	}

	public static function maskCommentsAndLiterals(source:String):String {
		var out = new StringBuf();
		var index = 0;
		var state = 0; // 0 code, 1 line comment, 2 block comment, 3 single quote, 4 double quote, 5 regex.
		var escaped = false;
		var interpolationDepths:Array<Int> = [];
		var interpolationStringStates:Array<Int> = [];
		while (index < source.length) {
			var current = source.charAt(index);
			var next = index + 1 < source.length ? source.charAt(index + 1) : "";
			if (state == 0) {
				if (interpolationDepths.length > 0 && current == "{") {
					var depthIndex = interpolationDepths.length - 1;
					interpolationDepths[depthIndex] = interpolationDepths[depthIndex] + 1;
					out.add(" ");
					index++;
					continue;
				}
				if (interpolationDepths.length > 0 && current == "}") {
					var depthIndex = interpolationDepths.length - 1;
					var nextDepth = interpolationDepths[depthIndex] - 1;
					out.add(" ");
					index++;
					if (nextDepth == 0) {
						interpolationDepths.pop();
						state = interpolationStringStates.pop();
						escaped = false;
					} else {
						interpolationDepths[depthIndex] = nextDepth;
					}
					continue;
				}
				if (current == "/" && next == "/") {
					out.add("  ");
					index += 2;
					state = 1;
					continue;
				}
				if (current == "/" && next == "*") {
					out.add("  ");
					index += 2;
					state = 2;
					continue;
				}
				if (current == "~" && next == "/") {
					out.add("  ");
					index += 2;
					state = 5;
					escaped = false;
					continue;
				}
				if (current == "'") {
					out.add(" ");
					index++;
					state = 3;
					escaped = false;
					continue;
				}
				if (current == "\"") {
					out.add(" ");
					index++;
					state = 4;
					escaped = false;
					continue;
				}
				out.add(current);
				index++;
				continue;
			}

			if (state == 1) {
				if (current == "\n") {
					out.add("\n");
					state = 0;
				} else {
					out.add(" ");
				}
				index++;
				continue;
			}

			if (state == 2) {
				if (current == "*" && next == "/") {
					out.add("  ");
					index += 2;
					state = 0;
				} else {
					out.add(current == "\n" ? "\n" : " ");
					index++;
				}
				continue;
			}

			if ((state == 3 || state == 4) && !escaped && current == "$" && next == "{") {
				out.add("  ");
				index += 2;
				interpolationDepths.push(1);
				interpolationStringStates.push(state);
				state = 0;
				continue;
			}

			out.add(current == "\n" ? "\n" : " ");
			if (escaped) {
				escaped = false;
			} else if (current == "\\") {
				escaped = true;
			} else if ((state == 3 && current == "'") || (state == 4 && current == "\"") || (state == 5 && current == "/")) {
				state = 0;
			}
			index++;
		}
		return out.toString();
	}

	static function skipWhitespace(source:String, start:Int):Int {
		var index = start;
		while (index < source.length) {
			var character = source.charAt(index);
			if (character != " " && character != "\t" && character != "\r" && character != "\n")
				break;
			index++;
		}
		return index;
	}

	static function isIdentifierChar(character:String):Bool {
		if (character == null || character.length == 0)
			return false;
		var code = character.charCodeAt(0);
		return (code >= "a".code && code <= "z".code)
			|| (code >= "A".code && code <= "Z".code)
			|| (code >= "0".code && code <= "9".code)
			|| character == "_";
	}
}
