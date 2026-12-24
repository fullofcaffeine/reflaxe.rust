import rust.HxRef;
import rust.Ref;

/**
	`EReg` (Rust target override)

	Why
	- Haxe's own class is a placeholder that each target replaces. Rust's standard library has no regular
	  expressions, and the usual crate has no lookaround and no backreferences, which Haxe code uses.

	What
	- The Haxe API with Perl syntax: groups (also named), lazy and possessive repetition, lookahead and
	  fixed-length lookbehind, atomic groups, backreferences, `\b`, `\d`, `\w`, `\s`, POSIX classes and the
	  letters `g`, `i`, `m`, `s` and `u`. As in Haxe's interpreter, all classes and the
	  letter `i` use Unicode, except `[:punct:]` and the like, which are ASCII. `\w` also accepts combining
	  vowel signs, because Rust counts them as letters.
	- Not supported, with an error when the expression is created: recursion, conditions, callouts and
	  Unicode properties other than `\p{L}`, `\p{Lu}`, `\p{Ll}` and `\p{N}`.
	- `split` with an expression that matches the empty text keeps every character. (Haxe's interpreter
	  drops the last one.)
	- A match that needs more than ten million steps back throws, as in the interpreter.
	- In metal, `matched` returns "" for a group that took no part in the match, because a metal `String`
	  cannot be null.

	How
	- `ereg_native.rs` compiles the pattern and searches. This class keeps the last text and the byte
	  positions of its groups, and converts them to character positions only where Haxe code sees them.
	- The compiler ships the matcher only with programs that use `EReg`.
**/
final class EReg {
	final pattern:HxRef<ERegPattern>;
	final global:Bool;
	final source:String;
	final options:String;
	var text:String = "";
	// The byte positions of the last match and its groups; empty when there is no match.
	var found:Array<Int> = [];

	public function new(r:String, opt:String) {
		pattern = ERegNative.compile(r, opt);
		global = opt.indexOf("g") >= 0;
		source = r;
		options = opt;
		var problem = ERegNative.problem(pattern);
		if (problem != "")
			throw problem;
	}

	/** Tells if the expression matches a part of `s`. **/
	public function match(s:String):Bool
		return search(s, 0, -1);

	/**
		The text of the last match (0) or of its group `n`: null when the group took no part in the match.
		Throws when there is no match or no such group.
	**/
	public function matched(n:Int):String {
		requireMatch();
		if (n < 0 || n * 2 >= found.length)
			throw "Invalid group";
		var start = found[n * 2];
		if (start < 0)
			return #if rust_string_nullable null #else "" #end;
		return part(start, found[n * 2 + 1]);
	}

	/** The text before the last match. **/
	public function matchedLeft():String {
		requireMatch();
		return part(0, found[0]);
	}

	/** The text after the last match. **/
	public function matchedRight():String {
		requireMatch();
		return part(found[1], ERegNative.byteLength(text));
	}

	/** The position and length of the last match, in characters. **/
	public function matchedPos():{pos:Int, len:Int} {
		requireMatch();
		return {pos: ERegNative.characters(text, 0, found[0]), len: ERegNative.characters(text, found[0], found[1])};
	}

	/** Tells if the expression matches from `pos` on, in at most `len` characters. **/
	public function matchSub(s:String, pos:Int, len:Int = -1):Bool {
		var start = ERegNative.after(s, 0, pos);
		var end = len < 0 || start < 0 ? -1 : ERegNative.after(s, start, len);
		if (start < 0) {
			text = s;
			found = [];
			return false;
		}
		return search(s, start, end);
	}

	/** Splits `s` at the first match, or at each match with the letter `g`. **/
	public function split(s:String):Array<String> {
		if (s == "")
			return [""];
		var parts:Array<String> = [];
		var kept = each(s, true, function(start, end) parts.push(part(start, end)));
		parts.push(part(kept, ERegNative.byteLength(s)));
		return parts;
	}

	/**
		Replaces the first match, or each match with the letter `g`, by `by`, where `$1` to `$9` are the
		groups and `$$` is `$`.
	**/
	public function replace(s:String, by:String):String {
		var pieces = by.split("$");
		var out = new StringBuf();
		var kept = each(s, true, function(start, end) {
			out.add(part(start, end));
			out.add(pieces[0]);
			var i = 1;
			while (i < pieces.length) {
				var piece = pieces[i++];
				var digit:Null<Int> = piece.charCodeAt(0);
				if (digit != null && digit >= "1".code && digit <= "9".code && (digit - "0".code) * 2 < found.length) {
					var group = (digit - "0".code) * 2;
					if (found[group] >= 0)
						out.add(part(found[group], found[group + 1]));
					out.add(piece.substr(1));
				} else {
					out.add("$");
					if (digit == null && i < pieces.length)
						out.add(pieces[i++]);
					else
						out.add(piece);
				}
			}
		});
		out.add(part(kept, ERegNative.byteLength(s)));
		return out.toString();
	}

	/** Replaces the first match, or each match with the letter `g`, by the result of `f`. **/
	public function map(s:String, f:EReg->String):String {
		var out = new StringBuf();
		// As in Haxe, an empty match at the end of the text does not count here.
		var kept = each(s, false, function(start, end) {
			out.add(part(start, end));
			out.add(f(this));
			// `f` may have used this expression for another text.
			text = s;
		});
		out.add(part(kept, ERegNative.byteLength(s)));
		return out.toString();
	}

	/** `s` with a backslash before each character that has a meaning in an expression. **/
	public static function escape(s:String):String {
		var out = new StringBuf();
		for (i in 0...s.length) {
			var c = s.charAt(i);
			if ("\\.*+?|()[^$".indexOf(c) >= 0)
				out.add("\\");
			out.add(c);
		}
		return out.toString();
	}

	// Text of a value held in Dynamic: kept with the class, and only then. // dynamic-usage-guard: allow comment names the untyped value
	@:ifFeature("EReg.*") function toString():String
		return "~/" + source + "/" + options;

	function requireMatch():Void {
		if (found.length == 0)
			throw "Invalid regex operation because no match was made";
	}

	function search(s:String, start:Int, end:Int):Bool {
		text = s;
		found = ERegNative.find(pattern, s, start, end);
		if (found.length == 1) {
			found = [];
			throw "Regular expression needs too many steps for this text";
		}
		return found.length > 0;
	}

	/**
		Calls `visit` for the first match, or for each match with the letter `g`, with the byte range of the
		text between the previous match and this one. Returns where the text after the last match starts.
		`atEnd` tells whether to search at the end of the text too, where only an empty match is possible.
	**/
	function each(s:String, atEnd:Bool, visit:(start:Int, end:Int) -> Void):Int {
		var length = ERegNative.byteLength(s);
		var kept = 0;
		var from = 0;
		while (from >= 0 && (atEnd ? from <= length : from < length) && search(s, from, -1)) {
			var start = found[0];
			var end = found[1];
			visit(kept, start);
			kept = end;
			if (!global)
				break;
			// After an empty match, the next character belongs to the text between the matches.
			from = end > start ? end : ERegNative.after(s, end, 1);
		}
		return kept;
	}

	function part(start:Int, end:Int):String
		return ERegNative.slice(text, start, end);
}

@:native("crate::ereg_native::Pattern")
private extern class ERegPattern {}

/** The functions of `ereg_native.rs`. Positions are byte offsets. **/
@:native("crate::ereg_native::ERegNative")
@:rustExtraSrc("haxe/native/ereg_native.rs")
private extern class ERegNative {
	static function compile(source:Ref<String>, options:Ref<String>):HxRef<ERegPattern>;
	static function problem(pattern:Ref<HxRef<ERegPattern>>):String;
	static function find(pattern:Ref<HxRef<ERegPattern>>, text:Ref<String>, start:Int, end:Int):Array<Int>;
	static function slice(text:Ref<String>, start:Int, end:Int):String;
	@:native("byte_length") static function byteLength(text:Ref<String>):Int;
	static function characters(text:Ref<String>, start:Int, end:Int):Int;
	static function after(text:Ref<String>, start:Int, count:Int):Int;
}
