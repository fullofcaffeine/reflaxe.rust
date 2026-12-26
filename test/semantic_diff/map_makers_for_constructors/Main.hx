class Reg<K> { final make:Void->Map<K, Int>; public function new(make:Void->Map<K, Int>) { this.make = make; } public function fresh(k:K):Int { var m = make(); m.set(k, 5); return m.get(k); } }
class Main { static function main() { var r = new Reg(() -> new Map<String, Int>()); Sys.println(r.fresh("a")); var i = new Reg(() -> new Map<Int, Int>()); Sys.println(i.fresh(3)); } }
