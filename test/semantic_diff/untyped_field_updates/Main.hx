class Main {
	static function dyn(v:Dynamic):Dynamic return v; // dynamic-usage-guard: allow untyped values are the subject of this test
	static function step(l:String, v:Dynamic):Dynamic { Sys.println(l); return v; } // dynamic-usage-guard: allow untyped values are the subject of this test
	static function main() {
		var objs:Dynamic = dyn([{n: 1}]); // dynamic-usage-guard: allow untyped values are the subject of this test
		step("r", objs)[step("i", 0)].n += step("v", 2);
		Sys.println(objs[0].n);
		var code:Dynamic = 65; // dynamic-usage-guard: allow untyped values are the subject of this test
		Sys.println(String.fromCharCode(code));
		Sys.println("hello".charAt(dyn(1)) + "hello".substr(dyn(1), dyn(2)));
	}
}
