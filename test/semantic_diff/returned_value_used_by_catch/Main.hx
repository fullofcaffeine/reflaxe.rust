class Main {
	var items:Array<String> = [];
	function new() {}
	static function guarded(n:Int):Array<String> { var r = ["a"]; r.push("b" + n); try { if (n > 2) throw "many"; return r; } catch (e:String) { r.push(e); return r; } }
	static function named(n:Int):String { var s = "x" + n; try { if (n == 1) throw 1; return s; } catch (e:Int) return s + "!"; }
	static function deep(n:Int):Array<Int> { var r = [n]; try { try { if (n == 1) throw 1; return r; } catch (e:Int) { if (n == 1) throw "in"; return r; } } catch (e:String) { r.push(9); return r; } }
	static function closure(n:Int):() -> Int { var r = [n]; try { var f = () -> r.length; if (n == 0) throw "z"; return f; } catch (e:String) { r.push(1); return () -> r.length * 10; } }
	function chain(n:Int):Main { try { if (n == 0) throw "e"; items.push("ok"); return this; } catch (e:String) { items.push(e); return this; } }
	static function main() {
		Sys.println(guarded(1).join(",") + guarded(3).join(",")); Sys.println(named(0) + named(1)); Sys.println(deep(1).join("") + deep(2).join("")); Sys.println(closure(0)() + closure(4)()); Sys.println(new Main().chain(0).chain(1).items.join(","));
	}
}
