class Gen<T> { public var run:() -> T; public function new(value:T) { run = () -> value; } }
class Main { static function main() { var gen = new Gen(4); var r:{var run:() -> Int;} = gen; Sys.println(r.run()); } }
