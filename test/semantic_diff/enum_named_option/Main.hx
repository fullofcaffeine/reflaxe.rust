enum Option { Nothing; Maybe(v:Null<Int>); Text(s:Null<String>); }
class Holder { public var o:Null<Int>; public function new() {} }
class Main { static function read(o:Option):Null<Int> return switch (o) { case Maybe(v): v; case _: null; }
	static function main() { Sys.println(read(Maybe(null)) == null); Sys.println(read(Maybe(4))); var n:Null<Int> = read(Nothing); Sys.println(n == null); Sys.println(Maybe(3)); Sys.println(new Holder().o == null); } }
