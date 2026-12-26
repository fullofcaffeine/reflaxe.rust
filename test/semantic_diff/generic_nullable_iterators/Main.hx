class Main {
	static function it<U>(a:Array<Null<U>>):Iterator<Null<U>> return a.iterator();
	static function drain<U>(i:Iterator<Null<U>>):Int { var n = 0; while (i.hasNext()) if (i.next() == null) n++; return n; }
	static function rec<U>(a:Null<U>):{v:Null<U>, l:Array<Null<U>>} return {v: a, l: [a, null]};
	static function val<U>(r:{v:Null<U>, l:Array<Null<U>>}):Null<U> return r.v == null ? r.l[0] : r.v;
	static function kv<U>(a:Array<Null<U>>):String { var s = ""; for (i => x in a) s += i + (x == null ? "n" : "v"); return s; }
	static function lst<U>(a:Array<Null<U>>):haxe.ds.List<Null<U>> { var l = new haxe.ds.List(); for (x in a) l.add(x); return l; }
	static function up<U>(a:Array<Null<U>>, v:U) { a[a.length + 1] = v; a.insert(0, null); a.unshift(v); }
	static function ends<U>(a:Array<Null<U>>):Array<Null<U>> { var p = a.pop(); var q = a.shift(); return [q, p].concat(a); }
	static function has<U>(a:Array<Null<U>>, v:Null<U>):Int return (a.contains(v) ? 1 : 0) + a.indexOf(v) * 10;
	static function main() {
		var i = it(["a", null]); Sys.println(i.next()); Sys.println(i.next()); Sys.println(drain(it([1, null, null])) + drain(["x", null].iterator()));
		Sys.println(rec("r").v); Sys.println(rec("r").l); Sys.println(val(rec("z"))); Sys.println(val(rec(7))); Sys.println(val({v: null, l: ["k"]}));
		Sys.println(kv(["a", null]) + kv([null, 2])); Sys.println(lst(["a", null]).length); Sys.println(lst([1, null]).first());
		var s:Array<Null<String>> = ["m"]; up(s, "u"); Sys.println(s); Sys.println(ends(s)); var n:Array<Null<Float>> = [1.5]; up(n, 2.5); Sys.println(n); Sys.println(ends(n));
		Sys.println(has(["a", null], null)); Sys.println(has(["a", null], "a")); Sys.println(has([1, null], null)); Sys.println(has([1, null], 5));
	}
}
