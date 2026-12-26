interface Vis<R> { function num(n:Int):R; }
class Num { final n:Int; public function new(n) this.n = n; public function accept<R>(v:Vis<R>):R return v.num(n); public static function run<R>(n:Num, v:Vis<R>):R return n.accept(v); }
class Show implements Vis<String> { public function new() {} public function num(n:Int) return "n" + n; }
class Main { static function go<Q>(n:Num, v:Vis<Q>):Q return n.accept(v); static function main() { var n = new Num(2); Sys.println(n.accept(new Show())); Sys.println(Num.run(n, new Show())); Sys.println(go(n, new Show())); } }
