class AnyConv<X> { final d:X; public function new(d:X) this.d = d; public function one() return Std.string(d); }
class Main { static function main() { Sys.println(new AnyConv<Array<Null<Int>>>([null, 1]).one()); Sys.println(new AnyConv<Array<Null<Float>>>([1.5, null]).one()); Sys.println(new AnyConv<Array<Null<Bool>>>([null, true]).one()); } }
