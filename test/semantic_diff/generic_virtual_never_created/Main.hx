interface Node { function map<R>(f:Int->R):Array<R>; }
class Never implements Node { public function new() {} public function map<R>(f:Int->R):Array<R> return []; }
class Leaf<T> implements Node { final v:T; public function new(v:T) this.v = v; public function map<R>(f:Int->R):Array<R> return [f(1)]; }
class Main { static function count(n:Null<Node>):Int return n == null ? 0 : n.map(i -> i).length; static function main() Sys.println(count(null)); }
