import haxe.ds.StringMap; import haxe.ds.ReadOnlyArray;
enum Tok { TNum(v:Float); TId(s:String); TOp(c:String); TEnd; }
enum Ex { Num(v:Float); Var(n:String); Bin(op:String, l:Ex, r:Ex); Neg(e:Ex); Call(f:String, args:ReadOnlyArray<Ex>); Let(n:String, v:Ex, body:Ex); }
class SyntaxError extends haxe.Exception { public final at:Int; public function new(msg:String, at:Int) { super(msg + " at " + at); this.at = at; } }
class Lexer { final src:String; var pos = 0; public var tok(default, null):Tok = TEnd; public var start(default, null) = 0; static final word = ~/^[a-z_][a-z0-9_]*/i; static final num = ~/^[0-9]+(\.[0-9]+)?/;
	public function new(src) { this.src = src; next(); }
	public function next():Tok { var old = tok; while (pos < src.length && StringTools.isSpace(src, pos)) pos++; start = pos; var rest = src.substr(pos); tok = if (rest == "") TEnd; else if (num.match(rest)) { pos += num.matched(0).length; TNum(Std.parseFloat(num.matched(0))); } else if (word.match(rest)) { pos += word.matchedPos().len; TId(word.matched(0)); } else { pos++; TOp(rest.charAt(0)); }; return old; } }
class Parser { final lx:Lexer; static final prec:Map<String, Int> = ["+" => 1, "-" => 1, "*" => 2, "/" => 2, "^" => 3];
	public function new(s) lx = new Lexer(s);
	function expect(c:String) switch (lx.next()) { case TOp(o) if (o == c): case t: throw new SyntaxError("expected " + c + " but got " + show(t), lx.start); }
	static function show(t:Tok) return switch t { case TNum(v): "" + v; case TId(s) | TOp(s): s; case TEnd: "end"; }
	public function all():Ex { var e = expr(0); if (!lx.tok.match(TEnd)) throw new SyntaxError("left over " + show(lx.tok), lx.start); return e; }
	function expr(min:Int):Ex { var l = atom(); while (true) switch (lx.tok) { case TOp(o) if (prec.exists(o) && prec[o] >= min): lx.next(); l = Bin(o, l, expr(o == "^" ? prec[o] : prec[o] + 1)); case _: return l; } }
	function atom():Ex return switch (lx.next()) { case TNum(v): Num(v); case TId("let"): var n = switch lx.next() { case TId(s): s; case t: throw new SyntaxError("name, not " + show(t), lx.start); }; expect("="); var v = expr(0); expect(";"); Let(n, v, expr(0)); case TId(n) if (lx.tok.match(TOp("("))): lx.next(); var args = []; while (!lx.tok.match(TOp(")"))) { args.push(expr(0)); if (lx.tok.match(TOp(","))) lx.next(); } expect(")"); Call(n, args); case TId(n): Var(n); case TOp("-"): Neg(expr(2)); case TOp("("): var e = expr(0); expect(")"); e; case t: throw new SyntaxError("unexpected " + show(t), lx.start); } }
class Env { final vars = new StringMap<Float>(); final up:Null<Env>; public function new(?up) this.up = up; public function get(n:String):Null<Float> return vars.exists(n) ? vars.get(n) : up?.get(n); public function set(n, v) { vars.set(n, v); return this; } }
class Main {
	static final funs:Map<String, Array<Float>->Float> = ["max" => a -> Lambda.fold(a, Math.max, Math.NEGATIVE_INFINITY), "sum" => a -> { var s = 0.; for (x in a) s += x; s; }, "sqrt" => a -> Math.sqrt(a[0])];
	static function eval(e:Ex, env:Env):Float return switch e { case Num(v): v; case Var(n): env.get(n) ?? throw 'unknown $n'; case Neg(e): -eval(e, env); case Let(n, v, b): eval(b, new Env(env).set(n, eval(v, env))); case Call(f, a): final fn = funs[f]; if (fn == null) throw 'no $f'; fn([for (x in a) eval(x, env)]); case Bin(op, l, r): final a = eval(l, env), b = eval(r, env); switch op { case "+": a + b; case "-": a - b; case "*": a * b; case "/": b == 0 ? throw "div" : a / b; case "^": Math.pow(a, b); case _: throw op; } }
	static function simp(e:Ex):Ex return switch e { case Bin("+", x, Num(0)) | Bin("+", Num(0), x) | Bin("*", x, Num(1)) | Bin("*", Num(1), x): simp(x); case Bin("*", _, Num(0)) | Bin("*", Num(0), _): Num(0); case Bin(o, l, r): var a = simp(l), b = simp(r); if (Type.enumEq(a, l) && Type.enumEq(b, r)) e; else simp(Bin(o, a, b)); case Neg(Neg(x)): simp(x); case Call(f, a): Call(f, a.map(simp)); case _: e; }
	static function text(e:Ex):String return switch e { case Num(v): "" + v; case Var(n): n; case Neg(e): "-" + text(e); case Bin(o, l, r): '(${text(l)}$o${text(r)})'; case Call(f, a): f + "(" + a.map(text).join(",") + ")"; case Let(n, v, b): 'let $n=${text(v)};${text(b)}'; }
	static function main() { var env = new Env().set("x", 3).set("y", 4);
		for (s in ["1+2*3", "2^3^2", "-(x+1)*2", "let z = x*x; sqrt(z + y^2)", "max(1, x, sum(y,y))", "(x*1+0)*(y+0*x)", "1 +", "(1", "foo(2)", "q", "1/0", "3 4", "let 5"])
			try { var e = new Parser(s).all(); Sys.println(s + " => " + text(simp(e)) + " = " + eval(e, env)); } catch (e:SyntaxError) Sys.println(s + " !! " + e.message + " [" + e.at + "]") catch (e:String) Sys.println(s + " ?? " + e); }
}
