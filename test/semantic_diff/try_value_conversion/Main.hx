// A try expression converts the value of its body and of each handler to the type that is expected (haxe_rust-p906.1).
class Main {
	static function f(n:Int):String { if (n > 1) throw new haxe.io.Eof(); return "f" + n; }
	static function nullable(n:Int):Null<Int> return try { if (n > 1) throw "x"; n; } catch (e:String) null;
	static function dyn(n:Int):Dynamic return try { if (n > 1) throw "x"; n; } catch (e:String) e; // dynamic-usage-guard: allow the test reads an untyped value
	static function main() {
		Sys.println(try f(1) catch (e:haxe.io.Eof) "end");
		Sys.println(try { f(2); } catch (e:haxe.io.Eof) "end");
		Sys.println(try 5 catch (e:haxe.Exception) 6);
		var kept = "kept";
		Sys.println(try kept catch (e:haxe.Exception) "no");
		Sys.println(kept);
		Sys.println(try { throw "a"; } catch (e:String) e + "b");
		Sys.println(nullable(1) + " " + nullable(2));
		Sys.println(dyn(1) + " " + dyn(2));
		var x:Null<Int> = try Std.parseInt("7") catch (e:String) 3;
		Sys.println(x);
		Sys.println(try { if (kept == "z") 1 else throw 2; } catch (e:Int) [e]);
		Sys.println(try switch (kept) { case "kept": 4; case _: throw "q"; } catch (e:String) 0);
	}
}
