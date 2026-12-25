class Main { static function id<T>(v:T):T return v;
	static function main() { var given:Null<Int> = id(null); Sys.println(given == null); } }
