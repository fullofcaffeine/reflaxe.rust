class Main {
	static final data:Map<Int, String> = [1 => "a", 2 => "b", 3 => "c"];
	static function all(ids:Array<Int>, ?f:String->Bool):Array<String> { var r = [for (i in ids) data[i]]; return f == null ? r : r.filter(f); }
	static function early(ids:Array<Int>, n:Int):Array<String> { var r = [for (i in ids) data[i]]; if (n == 0) return r; r.push("z"); for (i in 0...n) { if (r.length > 5) return r; r.push("" + i); } return r; }
	static function pick(k:Int):Array<String> { var r = [data[1]]; switch (k) { case 0: r.push("zero"); return r; case 1: return r.concat(["one"]); case _: r.pop(); } return []; }
	static function loop():Array<Array<String>> { var out:Array<Array<String>> = []; for (i in 1...4) { var r = [data[i]]; r.push("" + i); out.push(r); } return out; }
	static function guarded(ids:Array<Int>):Array<String> { var r = [for (i in ids) data[i]]; try { if (r.length > 2) throw "many"; return r; } catch (e:String) { r.push(e); return r; } }
	static function main() {
		Sys.println(all([1, 2, 3]).join("") + all([1, 2, 3], s -> s != "b").join("")); Sys.println(early([1], 0).join("") + early([1, 2], 9).join("") + early([3], 1).join(""));
		Sys.println(pick(0).join(",") + pick(1).join(",") + pick(2).length); Sys.println(loop().map(r -> r.join("-")).join(" ")); Sys.println(guarded([1, 2]).join("") + guarded([1, 2, 3]).join(""));
	}
}
