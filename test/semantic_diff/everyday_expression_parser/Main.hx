// tokenizer + parser + evaluator with recursion, exceptions, enum recursion, pattern guards
enum Token { TNum(v:Float); TOp(c:String); TIdent(s:String); TOpen; TClose; TEof; }
enum Expr { Num(v:Float); Var(n:String); Bin(op:String, l:Expr, r:Expr); Neg(e:Expr); Call(n:String, args:Array<Expr>); }
class ParseError extends haxe.Exception { public final at:Int; public function new(m:String, at:Int) { super(m); this.at = at; } }
class Lexer { final src:String; var i = 0; public function new(s) src = s; public var pos(get, never):Int; inline function get_pos() return i;
	public function next():Token { while (i < src.length && StringTools.isSpace(src, i)) i++; if (i >= src.length) return TEof; var c = src.charCodeAt(i);
		return switch c { case '('.code: i++; TOpen; case ')'.code: i++; TClose; case '+'.code | '-'.code | '*'.code | '/'.code | ','.code: i++; TOp(String.fromCharCode(c));
			case _ if (c >= '0'.code && c <= '9'.code): var st = i; while (i < src.length && ~/[0-9.]/.match(src.charAt(i))) i++; TNum(Std.parseFloat(src.substring(st, i)));
			case _ if (~/[a-z]/i.match(src.charAt(i))): var b = new StringBuf(); while (i < src.length && ~/[a-z]/i.match(src.charAt(i))) b.add(src.charAt(i++)); TIdent(b.toString());
			case _: throw new ParseError('bad char "${src.charAt(i)}"', i); } } }
class Parser { var lex:Lexer; var tok:Token; public function new(s:String) { lex = new Lexer(s); tok = lex.next(); }
	function eat():Token { var t = tok; tok = lex.next(); return t; }
	public function parse():Expr { var e = expr(0); if (!tok.match(TEof)) throw new ParseError("trailing " + tok, lex.pos); return e; }
	static var prec = ["+" => 1, "-" => 1, "*" => 2, "/" => 2];
	function expr(min:Int):Expr { var l = atom(); while (true) switch tok { case TOp(o) if (prec.exists(o) && prec[o] > min): eat(); l = Bin(o, l, expr(prec[o])); case _: return l; } }
	function atom():Expr return switch eat() { case TNum(v): Num(v); case TOp("-"): Neg(atom()); case TOpen: var e = expr(0); if (!eat().match(TClose)) throw new ParseError("expected )", lex.pos); e;
		case TIdent(n): if (tok == TOpen) { eat(); var a = []; while (tok != TClose) { a.push(expr(0)); switch tok { case TOp(","): eat(); case _: } } eat(); Call(n, a); } else Var(n); case t: throw new ParseError('unexpected $t', lex.pos); } }
class Main { static final fns:Map<String, Array<Float>->Float> = ["max" => a -> { var m = a[0]; for (x in a) m = Math.max(m, x); m; }, "sum" => a -> Lambda.fold(a, (x, y) -> x + y, 0.0)];
	static function eval(e:Expr, env:Map<String, Float>):Float return switch e { case Num(v): v; case Var(n): var v = env[n]; if (v == null) throw 'unbound $n'; v; case Neg(x): -eval(x, env);
		case Bin("+", l, r): eval(l, env) + eval(r, env); case Bin("-", l, r): eval(l, env) - eval(r, env); case Bin("*", l, r): eval(l, env) * eval(r, env); case Bin(_, l, r): eval(l, env) / eval(r, env); case Call(n, a): fns[n](a.map(eval.bind(_, env))); }
	static function main() for (s in ["1+2*3", "-(4-6)*x", "max(1, 7/2, y)+sum(1,2,3)", "2 $ 3", "(1", "z*2", "1 2", ""]) try { var e = new Parser(s).parse(); Sys.println('$s => ${eval(e, ["x" => 2.5, "y" => 3])} $e'); } catch (e:ParseError) Sys.println('$s: ${e.message} @${e.at}') catch (e:String) Sys.println("error " + e); }
