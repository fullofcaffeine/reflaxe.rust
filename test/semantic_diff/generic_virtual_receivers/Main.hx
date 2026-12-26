interface Node { function map<R>(f:Int->R):Array<R>; }
class One implements Node { public function new() {} public function map<R>(f:Int->R):Array<R> return [f(1)]; }
class Two extends One { public function new() super(); override public function map<R>(f:Int->R):Array<R> return super.map(f).concat([f(2)]); }
typedef Alias = Node;
class Main { static function run<T:Node>(n:T):String return n.map(i -> "r" + i).join(",");
	static function opt(?n:Node):Int return n == null ? -1 : n.map(i -> i * 10).length;
	static function main() { var n:Alias = new Two(); Sys.println(n.map(i -> i + 0.5)); var o:One = new Two(); Sys.println(o.map(i -> i > 1)); Sys.println(run(n)); Sys.println(run(o)); Sys.println(opt()); Sys.println(opt(n)); var nn:Null<One> = o; Sys.println(nn.map(i -> i)); var l:Array<Node> = [n, o, new One()]; Sys.println(l.map(x -> x.map(i -> i))); var f:(Int->String)->Array<String> = n.map; Sys.println(f(i -> "f" + i)); } }
