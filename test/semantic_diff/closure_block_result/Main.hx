// A closure body of several statements returns its last value as Dynamic (haxe_rust-p906.1).
class P { public function new() {} public function at():{pos:Int, len:Int} return {pos: 1, len: 2}; }
class Main { static function t(f:Void->Dynamic) Sys.println(Std.string(f()).length); static function main() { t(() -> { var p = new P(); p.at(); }); t(() -> { var p = 1; p + 1; }); t(function() { var p = new P(); return p.at(); }); } } // dynamic-usage-guard: allow the closure returns an untyped value
