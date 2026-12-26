interface Visitor<R> { function num(n:Int):R; function add(a:Expr, b:Expr):R; function neg(e:Expr):R; }
abstract class Expr { public abstract function accept<R>(v:Visitor<R>):R; }
class Num extends Expr { final n:Int; public function new(n) this.n = n; public function accept<R>(v:Visitor<R>):R return v.num(n); }
class Add extends Expr { final a:Expr; final b:Expr; public function new(a, b) { this.a = a; this.b = b; } public function accept<R>(v:Visitor<R>):R return v.add(a, b); }
class Neg extends Expr { final e:Expr; public function new(e) this.e = e; public function accept<R>(v:Visitor<R>):R return v.neg(e); }
class Eval implements Visitor<Int> { public function new() {} public function num(n:Int) return n; public function add(a:Expr, b:Expr) return a.accept(this) + b.accept(this); public function neg(e:Expr) return -e.accept(this); }
class Show implements Visitor<String> { public function new() {} public function num(n:Int) return "" + n; public function add(a:Expr, b:Expr) return "(" + a.accept(this) + "+" + b.accept(this) + ")"; public function neg(e:Expr) return "-" + e.accept(this); }
class Main { static function main() {  var e:Expr = new Add(new Num(2), new Neg(new Add(new Num(3), new Num(4)))); Sys.println(e.accept(new Show()) + "=" + e.accept(new Eval())); } }
