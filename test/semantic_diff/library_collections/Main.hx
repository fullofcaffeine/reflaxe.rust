import haxe.ds.*;
class Main { static function main() {
	var x = Xml.parse('<r a="1"><i n="x">one</i><i n="y"/><!-- c --></r>').firstElement(); for (e in x.elementsNamed("i")) Sys.println(e.get("n") + ":" + (e.firstChild() == null ? "" : e.firstChild().nodeValue)); x.addChild(Xml.createElement("z")); Sys.println(x.toString());
	var a = new haxe.xml.Access(x); Sys.println(a.att.a + a.nodes.i.length + a.has.b);
	var l = new List<Int>(); l.add(1); l.push(0); l.add(2); Sys.println(l.join("-") + l.length + l.filter(v -> v > 0).length + l.first() + l.last());
	var s = new GenericStack<String>(); s.add("a"); s.add("b"); Sys.println(s.pop() + s.first() + s.isEmpty());
	var o = new ObjectMap<{n:Int}, String>(); var k = {n: 1}; o.set(k, "v"); Sys.println(o.get(k) + o.exists({n: 1}));
	var b = new BalancedTree<Int, String>(); for (i in [3, 1, 2]) b.set(i, "t" + i); Sys.println([for (v in b) v].join(",") + b.exists(4));
	var e = new EnumValueMap<Option<Int>, Int>(); e.set(Some(1), 10); e.set(None, 0); Sys.println(e.get(Some(1)) + e.get(None));
	var arr = [5, 3, 9]; ArraySort.sort(arr, (p, q) -> q - p); Sys.println(arr); var v = new Vector<Int>(3); v[1] = 4; Sys.println(v.toArray().length + v[1]); Sys.println(new haxe.Template("::foreach xs::[::n::]::end:: ::if ok::yes::else::no::end::").execute({xs: [{n: 1}, {n: 2}], ok: true}));
	Sys.println(haxe.Serializer.run([1, 2])); Sys.println(Std.string((haxe.Unserializer.run("ai1i2h") : Array<Int>)));
	var d = new Date(2024, 1, 29, 12, 30, 5); Sys.println(DateTools.format(d, "%Y-%m-%d %H:%M:%S")); Sys.println(DateTools.delta(d, DateTools.days(1)).getDate() + " " + d.getDay() + " " + DateTools.getMonthDays(d));
	Sys.println(haxe.io.Path.join(["a", "../b", "c.txt"]) + haxe.io.Path.extension("x.tar.gz") + new haxe.io.Path("/q/w.e").file); Sys.println("a,b,,c".split(",").length + StringTools.urlEncode("a b&c") + StringTools.htmlEscape("<a>")); } }
