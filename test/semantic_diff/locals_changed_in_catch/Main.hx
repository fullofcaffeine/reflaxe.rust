class Main {
	static function f(s:String):Int { if (s == "") throw "empty"; if (s == "?") throw 5; return s.length; }
	static function count(words:Array<String>):Int { var good = 0, bad = 0; for (w in words) try { good += f(w); } catch (e:String) { bad++; } catch (e:Int) bad += e; return good * 100 + bad; }
	static function last(words:Array<String>):String { var seen = "", all = []; for (w in words) { try { f(w); seen += w; all.push(w); } catch (e:haxe.Exception) { seen = seen + "!"; all = []; } } return seen + all.length; }
	static function retry(times:Int):String { var left = times, result = null; while (result == null) { try { if (left > 1) throw "again"; result = "done " + left; } catch (e:String) { left--; if (left < 0) return "never"; } } return result; }
	static function nested():Int { var n = 0; try { n = 1; try { n = 2; throw "a"; } catch (e:String) { n += 10; throw "b"; } } catch (e:String) { n += 100; } var add = () -> n++; add(); return n; }
	static function main() {
		for (s in ["ab", ""]) { var n:Int; try { n = f(s); } catch (e:String) { n = -1; } Sys.println(n); }
		Sys.println(count(["ab", "", "c", "?"])); Sys.println(last(["ab", "", "c", "d"])); Sys.println(retry(3)); Sys.println(nested());
	}
}
