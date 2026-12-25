import haxe.Json;
typedef P = {price:Float, ?off:Float, tags:Array<Float>};
class Main {
	static function main() {
		var p:P = {price: 4, tags: [1, 2.5, 3.0, -0.0, 1e21, 0.1, 100000000]};
		Sys.println(Json.stringify(p));
		Sys.println(Json.stringify(p, null, "  "));
		Sys.println(Json.stringify(4.0)); Sys.println(Json.stringify([1.5, 2, Math.NaN, Math.POSITIVE_INFINITY]));
		Sys.println(Json.stringify({a: 1, b: 2.0}, (k, v) -> v));
		var back:P = Json.parse(Json.stringify(p)); Sys.println(back.price / 8);
		for (text in ["1000", "4.0", "-0.0", "2147483648", "2.50"]) {
			var v:Dynamic = Json.parse(text); // dynamic-usage-guard: allow the program prints parsed JSON
			Sys.println(text + " " + v + " " + Type.typeof(v) + " " + Json.stringify(v));
		}
	}
}
