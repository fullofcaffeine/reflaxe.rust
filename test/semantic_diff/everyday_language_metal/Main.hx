// A small language: tokens, parser with precedence, closures and errors with positions.
enum Token { TNum(v:Float); TId(s:String); TOp(s:String); TEnd; }
typedef Located = {token:Token, at:Int};
enum Node { Num(v:Float); Var(n:String); Bin(op:String, l:Node, r:Node); Fn(params:Array<String>, body:Node); Call(f:Node, args:Array<Node>); Let(n:String, v:Node, body:Node); If(c:Node, a:Node, b:Node); }
enum Value { VNum(v:Float); VFn(params:Array<String>, body:Node, env:Scope); VBuiltin(name:String, f:Array<Value>->Value); }
class SyntaxError extends haxe.Exception { public final at:Int; public function new(message:String, at:Int) { super('$message at $at'); this.at = at; } }
class Scope {
	final vars = new Map<String, Value>(); final parent:Null<Scope>;
	public function new(?parent:Scope) this.parent = parent;
	public function set(n:String, v:Value):Scope { vars.set(n, v); return this; }
	public function get(n:String):Value { var s = this; while (s != null) { var v = s.vars[n]; if (v != null) return v; s = s.parent; } throw 'unknown $n'; }
}
class Lexer {
	static final pattern = ~/^(\s*)([0-9]+(\.[0-9]+)?|[a-z]+|=>|==|[-+*\/(),=<])/;
	public static function run(s:String):Array<Located> {
		var out:Array<Located> = [], at = 0;
		while (StringTools.trim(s.substr(at)) != "") {
			if (!pattern.match(s.substr(at))) throw new SyntaxError("bad character", at + pattern_space(s, at));
			var text = pattern.matched(2); at += pattern.matched(1).length;
			var c = text.charCodeAt(0);
			out.push({at: at, token: if (c >= "0".code && c <= "9".code) TNum(Std.parseFloat(text)) else if (c >= "a".code && c <= "z".code) TId(text) else TOp(text)});
			at += text.length;
		}
		out.push({at: at, token: TEnd});
		return out;
	}
	static function pattern_space(s:String, at:Int):Int { var n = 0; while (StringTools.isSpace(s, at + n)) n++; return n; }
}
class Parser {
	static final levels = [["==", "<"], ["+", "-"], ["*", "/"]];
	final tokens:Array<Located>; var i = 0;
	public function new(s:String) tokens = Lexer.run(s);
	function peek() return tokens[i].token;
	function isOp(s:String):Bool return switch peek() { case TOp(o) if (o == s): true; case _: false; };
	function eat(s:String):Void if (isOp(s)) i++ else throw new SyntaxError('expected $s', tokens[i].at);
	function word(s:String):Bool { var yes = peek().match(TId(_ == s => true)); if (yes) i++; return yes; }
	function name():String return switch tokens[i++] { case {token: TId(s)}: s; case {at: at}: throw new SyntaxError("expected name", at); };
	public function program():Node { var n = expr(); if (peek() != TEnd) throw new SyntaxError("unexpected input", tokens[i].at); return n; }
	function expr():Node {
		if (word("let")) { var n = name(); eat("="); var v = expr(); if (!word("in")) throw new SyntaxError("expected in", tokens[i].at); return Let(n, v, expr()); }
		if (word("if")) { var c = expr(); word("then"); var a = expr(); word("else"); return If(c, a, expr()); }
		if (word("fn")) { eat("("); var ps = []; while (!isOp(")")) { ps.push(name()); if (isOp(",")) i++; } eat(")"); eat("=>"); return Fn(ps, expr()); }
		return level(0);
	}
	function level(n:Int):Node {
		if (n == levels.length) return call();
		var left = level(n + 1);
		while (true) switch peek() { case TOp(o) if (levels[n].contains(o)): i++; left = Bin(o, left, level(n + 1)); case _: return left; }
	}
	function call():Node {
		var f = atom();
		while (isOp("(")) { i++; var args = []; while (!isOp(")")) { args.push(expr()); if (isOp(",")) i++; } eat(")"); f = Call(f, args); }
		return f;
	}
	function atom():Node return switch tokens[i++].token {
		case TNum(v): Num(v); case TId(s): Var(s);
		case TOp("("): var e = expr(); eat(")"); e;
		case TOp("-"): Bin("-", Num(0), atom());
		case TOp(s): throw new SyntaxError('unexpected $s', tokens[i - 1].at); case TEnd: throw new SyntaxError("unexpected end", tokens[i - 1].at);
	};
}
class Main {
	static function num(v:Value):Float return switch v { case VNum(n): n; case VFn(ps, _, _): throw 'function of ${ps.length} is not a number'; case VBuiltin(n, _): throw '$n is not a number'; };
	static function eval(n:Node, env:Scope):Value return switch n {
		case Num(v): VNum(v); case Var(s): env.get(s); case Fn(ps, b): VFn(ps, b, env);
		case Let(s, v, b): var inner = new Scope(env); inner.set(s, eval(v, inner)); eval(b, inner);
		case If(c, a, b): num(eval(c, env)) != 0 ? eval(a, env) : eval(b, env);
		case Bin(op, l, r): var a = num(eval(l, env)), b = num(eval(r, env));
			VNum(switch op { case "+": a + b; case "-": a - b; case "*": a * b; case "/": if (b == 0) throw "division by zero"; a / b; case "<": a < b ? 1 : 0; case _: a == b ? 1 : 0; });
		case Call(f, args): var values = [for (a in args) eval(a, env)];
			switch eval(f, env) {
				case VFn(ps, _, _) if (ps.length != values.length): throw 'expected ${ps.length} arguments, got ${values.length}';
				case VFn(ps, b, e): var s = new Scope(e); for (i => p in ps) s.set(p, values[i]); eval(b, s);
				case VBuiltin(_, f): f(values); case VNum(v): throw '$v is not a function'; }
	};
	static function main() {
		var base = new Scope().set("max", VBuiltin("max", vs -> VNum(Lambda.fold(vs, (v, m) -> Math.max(num(v), m), Math.NEGATIVE_INFINITY))));
		for (s in ["1 + 2 * 3 - 4 / 2", "let f = fn(n) => if n < 2 then 1 else n * f(n - 1) in f(10)", "let add = fn(a) => fn(b) => a + b in add(3)(4)", "max(3, 9, 2) * 1.5", "(1 + 2", "1 + $", "1 / 0", "2(3)", "x", "let k = fn(a, b) => a in k(1)", "-(2 + 3) == -5", "max + 1"])
			Sys.println(s + " -> " + try Std.string(num(eval(new Parser(s).program(), base))) catch (e:SyntaxError) '${e.message} [${e.at}]' catch (e:String) "error: " + e);
	}
}
