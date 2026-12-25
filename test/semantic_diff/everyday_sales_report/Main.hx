// A report from text records: grouping, sorting by several keys, number formats and dates.
typedef Sale = {region:String, product:String, units:Int, price:Float, ?note:String};
typedef Totals = {units:Int, value:Float, products:Array<String>};
class Main {
	static final data = "north;pen;10;1.25\nsouth;ink;3;7.5;late\nnorth;ink;1;7.5\n\neast;pen;7;1.2\nsouth;pen;x;1\nnorth;cap;2;0.333;gift";
	static final errors:Array<String> = [];
	static function parse(line:String, number:Int):Null<Sale> {
		var f = line.split(";");
		if (f.length < 4) return null;
		var units = Std.parseInt(f[2]), price = Std.parseFloat(f[3]);
		if (units == null || Math.isNaN(price)) { errors.push('line ${number + 1}: ${f[2]}'); return null; }
		var sale:Sale = {region: f[0], product: f[1], units: units, price: price};
		if (f[4] != null) sale.note = f[4];
		return sale;
	}
	static function group<T, K>(items:Array<T>, key:T->K, same:(K, K)->Bool):Array<{key:K, items:Array<T>}> {
		var out:Array<{key:K, items:Array<T>}> = [];
		for (item in items) { var k = key(item); var g = Lambda.find(out, g -> same(g.key, k)); if (g == null) out.push(g = {key: k, items: []}); g.items.push(item); }
		return out;
	}
	static function by<T>(keys:Array<(T, T)->Int>):(T, T)->Int return (a, b) -> { for (k in keys) { var c = k(a, b); if (c != 0) return c; } return 0; };
	static function money(v:Float):String { var c = Math.round(v * 100); var whole = Std.string(Std.int(c / 100)), r = ~/(\d)(?=(\d{3})+$)/g; return r.replace(whole, "$1,") + "." + StringTools.lpad("" + c % 100, "0", 2); }
	static function cell(s:Any, w:Int):String { var t = Std.string(s); return w < 0 ? StringTools.lpad(t, " ", -w) : StringTools.rpad(t, " ", w); }
	static function main() {
		var sales = [for (i => line in data.split("\n")) parse(line, i)].filter(s -> s != null);
		sales.sort(by([(a:Sale, b:Sale) -> Reflect.compare(a.region, b.region), (a, b) -> b.units - a.units]));
		for (g in group(sales, s -> s.region, (a, b) -> a == b)) {
			var t:Totals = {units: 0, value: 0, products: []};
			for (s in g.items) { t.units += s.units; t.value += s.units * s.price; if (!t.products.contains(s.product)) t.products.push(s.product); }
			Sys.println(cell(g.key, 8) + cell(t.units, -5) + cell(money(t.value * 1000), -12) + "  " + t.products.join("/") + [for (s in g.items) if (s.note != null) " (" + s.note + ")"].join(""));
		}
		Sys.println(errors.join("; "));
		var best = Lambda.fold(sales, (s, b:Null<Sale>) -> b == null || s.units * s.price > b.units * b.price ? s : b, null);
		Sys.println(best.product + " " + (best.note ?? "none"));
		var day = new Date(2024, 1, 28, 23, 30, 5);
		for (i in 0...3) { Sys.print(DateTools.format(day, "%Y-%m-%d %H:%M:%S") + " " + day.getDay() + "; "); day = DateTools.delta(day, DateTools.days(1)); } Sys.println("");
		Sys.println(DateTools.getMonthDays(new Date(2023, 1, 1, 0, 0, 0)) + " " + Date.fromString("2020-05-06 07:08:09").toString());
		Sys.println([1234567.891, 0.005, 12.0].map(money).join(" ") + " " + StringTools.hex(48879, 6) + " " + Std.parseInt("0x1F") + " " + Std.string(1 / 3).substr(0, 6));
	}
}
