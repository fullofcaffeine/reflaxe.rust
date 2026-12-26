class Base { public var id = 1; public function new() {} }
class Kid extends Base { public var kidOnly = 5; public var URLPath = "a"; }
class Main {
	static function read<T:{var kidOnly:Int; var URLPath:String;}>(item:T):String { item.kidOnly++; item.URLPath += "b"; return item.kidOnly + item.URLPath; }
	static function main() { var kid = new Kid(); Sys.println(read(kid) + kid.kidOnly); }
}
