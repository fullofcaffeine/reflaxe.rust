class Base { public final name:String; public function new(name) this.name = name; }
class Kid extends Base {}
class Maker {
	var made = 0;
	public function new() {}
	public function maker():() -> Kid return () -> new Kid("kid" + ++made);
	public function namer():(Base) -> String return base -> base.name + made;
	public function plain():(Int) -> Int return n -> n + made;
}
class Main {
	static function make<T:{function maker():() -> Base;}>(item:T):String return item.maker()().name;
	static function names<T:{function namer():(Kid) -> String; function plain():(Int) -> Int;}>(item:T):String return item.namer()(new Kid("k")) + item.plain()(4);
	static function main() {
		var maker = new Maker();
		Sys.println(make(maker) + " " + make(maker) + " " + names(maker));
		var record:{function maker():() -> Base;} = maker;
		Sys.println(record.maker()().name + " " + maker.maker()().name);
	}
}
