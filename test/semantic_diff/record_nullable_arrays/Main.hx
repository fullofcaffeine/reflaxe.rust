class Main {
	static function val<T>(r:{v:Null<T>, l:Array<Null<T>>}):String return (r.v == null ? "none" : "some") + r.l.length + (r.l[0] == null);
	static function sum<T>(r:{v:Null<T>, l:Array<Null<T>>}):Int return r.l.length;
	static function make():Array<Int> return [4, 5];
	static function main() {
		var a = ["k"]; var n = [1, 2];
		var r:{l:Array<Null<String>>} = {l: a.copy()}; r.l.push(null); Sys.println(r.l.length + a.length);
		var q:{l:Array<Null<Int>>} = {l: n.copy()}; q.l.push(null); Sys.println(q.l); Sys.println(n);
		Sys.println(sum({v: null, l: a.copy()}) + sum({v: 1, l: (n.copy())}) + sum({v: 1, l: [for (i in n) i * 2]}));
		var nested:{o:{l:Array<Null<Int>>}} = {o: {l: [7]}}; nested.o.l.push(null); Sys.println(nested.o.l);
		Sys.println(val({v: null, l: ["k"]})); Sys.println(val({v: 1, l: [2, null]}));
	}
}
