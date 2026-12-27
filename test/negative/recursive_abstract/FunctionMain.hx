abstract Step(() -> Step) from () -> Step { public function call():Step return this(); }
class FunctionMain { static var n = 0; static function step():Step { n++; return step; }
	static function main() { var f:Step = step; f.call().call(); Sys.println(n); } }
