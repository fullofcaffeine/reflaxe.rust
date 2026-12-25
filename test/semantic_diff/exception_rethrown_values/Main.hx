import haxe.Exception;
class Main { static function main() {
	var r = try { try throw "a" catch (e:Exception) throw e; "x"; } catch (s:String) "String " + s; Sys.println(r);
	var q = try { try throw 5 catch (e:Exception) throw e; "x"; } catch (s:Int) "Int " + s; Sys.println(q);
	try { try throw "b" catch (e) throw new Exception("outer", e); } catch (e:Exception) Sys.println(e.message + " " + e.previous.message);
} }
