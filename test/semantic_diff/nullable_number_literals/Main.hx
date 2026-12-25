class Gauge {
	public static var limit:Null<Float> = 4;
	public static var count:Null<Int> = 3;
	public var rate:Null<Float> = 2;
	public var flag:Null<Bool> = true;
	public function new() {}
	public function current():Null<Float> return rate;
}
class SubGauge extends Gauge {
	public var extra:Null<Float> = 5;
	public function new() { super(); }
}
class Main {
	static function main() {
		var g = new SubGauge();
		var n:Null<Int> = 7;
		Sys.println(g.rate / 4 + " " + g.extra + " " + g.flag + " " + Gauge.limit / 8 + " " + Gauge.count);
		g.rate = n;
		Gauge.limit = n;
		Sys.println(g.rate + " " + Gauge.limit + " " + g.current());
		n = null;
		g.rate = n;
		Gauge.limit = null;
		Sys.println((g.rate == null) + " " + (Gauge.limit == null));
	}
}
