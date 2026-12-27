using StringTools;
using Lambda;
enum Token { TNum(v:Float); TOp(op:String); TOpen; TClose; TName(name:String); }
typedef Rule = { final name:String; final test:EReg; final make:String->Null<Token>; }
class LexError extends haxe.Exception { public final at:Int; public function new(message:String, at:Int) { super(message); this.at = at; } }
class Lexer {
	static final rules:Array<Rule> = [
		{name: "space", test: ~/^\s+/, make: _ -> null},
		{name: "number", test: ~/^\d+(\.\d+)?/, make: text -> TNum(Std.parseFloat(text))},
		{name: "name", test: ~/^[a-z]+/i, make: text -> TName(text.toLowerCase())},
		{name: "op", test: ~/^[-+*\/^]/, make: TOp},
		{name: "paren", test: ~/^[()]/, make: text -> text == "(" ? TOpen : TClose}
	];
	public static function run(input:String):Array<Token> {
		var at = 0, out = [];
		while (at < input.length) {
			var rest = input.substr(at), hit = false;
			for (rule in rules)
				if (rule.test.match(rest)) {
					var text = rule.test.matched(0);
					switch rule.make(text) { case null: case token: out.push(token); }
					at += text.length;
					hit = true;
					break;
				}
			if (!hit) throw new LexError('bad character "${rest.charAt(0)}"', at);
		}
		return out;
	}
}
class Parser {
	final tokens:Array<Token>; var at = 0; final env:Map<String, Float>;
	static final power = ["+" => 1, "-" => 1, "*" => 2, "/" => 2, "^" => 3];
	public function new(tokens, env) { this.tokens = tokens; this.env = env; }
	function peek():Null<Token> return tokens[at];
	function atom():Float return switch tokens[at++] {
		case TNum(v): v;
		case TName(env.get(_) => value) if (value != null): value;
		case TName(name): throw 'unknown $name';
		case TOp("-"): -climb(3);
		case TOpen: var inner = climb(0); if (!peek().match(TClose)) throw "missing )"; at++; inner;
		case other: throw 'unexpected $other';
	}
	public function climb(min:Int):Float {
		var left = atom();
		while (true) switch peek() {
			case TOp(op) if (power[op] >= min):
				at++;
				var right = climb(op == "^" ? power[op] : power[op] + 1);
				left = switch op { case "+": left + right; case "-": left - right; case "*": left * right; case "/": left / right; case _: Math.pow(left, right); };
			case _: break;
		}
		return left;
	}
}
class Main { static function main() {
	var env = ["x" => 3.0, "half" => 0.5];
	for (source in ["1 + 2 * 3", "(1 + 2) * x", "2 ^ 3 ^ 2", "-x + 10 / 4", "half * 8 - y", "1 $ 2", "(1 + 2"]) {
		var line = try Std.string(new Parser(Lexer.run(source), env).climb(0)) catch (e:LexError) '${e.message} at ${e.at}' catch (e:String) 'error: $e' catch (e:haxe.Exception) "other";
		Sys.println(source.rpad(" ", 16) + "= " + line);
	}
	Sys.println(Lexer.run("a+1").map(t -> t.getName()).join(" ") + Lexer.run("((").count(t -> t == TOpen));
} }
