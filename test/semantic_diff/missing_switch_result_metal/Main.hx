enum abstract Level(Int) from Int { var Low = 1; var High = 2; }
enum Color { Red; Green; }
class Main {
	static function nint(l:Level):Null<Int> { switch (l) { case Low: return 1; case High: return 2; } }
	static function exprN(l:Level):Null<Int> { var v:Null<Int> = switch (l) { case Low: 1; case High: 2; }; return v; }
	static function nf(l:Level):Null<Float> { return switch (l) { case Low: 1.5; case High: 2; } }
	static function tr(c:Color):Null<Int> { try { switch (c) { case Red: return 1; case Green: throw "g"; } } catch (e:Dynamic) { return 9; } } // dynamic-usage-guard: allow the catch-all form of a Haxe catch
	static function tl(l:Level):Null<Int> { try { switch (l) { case Low: return 1; case High: throw "g"; } } catch (e:Dynamic) { return 9; } } // dynamic-usage-guard: allow the catch-all form of a Haxe catch
	static function ts(c:Color):Null<String> { try { switch (c) { case Red: return "r"; case Green: throw "g"; } } catch (e:Dynamic) { return null; } } // dynamic-usage-guard: allow the catch-all form of a Haxe catch
	static function main() {
		var bad:Level = 7;
		Sys.println(nint(bad)); Sys.println(nint(Low)); Sys.println(exprN(bad)); Sys.println(exprN(High)); Sys.println(nf(bad)); Sys.println(nf(Low));
		Sys.println(tr(Red)); Sys.println(tr(Green)); Sys.println(tl(bad)); Sys.println(tl(High)); Sys.println(ts(Red)); Sys.println(ts(Green));
	}
}
