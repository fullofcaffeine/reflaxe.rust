class Resource { static var open = 0; public static var log:Array<String> = []; public final name:String; var closed = false; public function new(name) { this.name = name; open++; log.push("+" + name); } public function close():Void { if (closed) throw new haxe.exceptions.PosException("closed twice " + name); closed = true; open--; log.push("-" + name); } public static function left() return open;
	public static function with<T>(r:Resource, f:Resource->T):T { var out:T; try { out = f(r); } catch (e) { r.close(); throw e; } r.close(); return out; } }
class HttpError extends haxe.Exception { public final code:Int; public function new(code:Int, ?msg:String, ?prev:haxe.Exception) { super(msg ?? "HTTP " + code, prev); this.code = code; } }
class NotFound extends HttpError { public function new(what:String) super(404, what + " not found"); }
class Main {
	static function retry<T>(times:Int, f:Int->T, ?ok:haxe.Exception->Bool):T { var last:Null<haxe.Exception> = null; for (i in 1...times + 1) try return f(i) catch (e:haxe.Exception) { last = e; if (ok != null && !ok(e)) break; } throw new HttpError(503, "gave up", last); }
	static function kind(f:Void->Void):String return try { f(); "fine"; } catch (e:NotFound) "nf:" + e.message + e.code catch (e:HttpError) "http:" + e.message + (e.previous == null ? "" : "<" + e.previous.message) catch (e:String) "text:" + e catch (e:Int) "int:" + (e + 1) catch (e:haxe.ValueException) "value:" + Std.string(e.value) catch (e:haxe.Exception) "ex:" + e.message;
	static function main() {
		Sys.println(Resource.with(new Resource("a"), r -> r.name.length)); Sys.println(kind(() -> Resource.with(new Resource("b"), r -> { Resource.with(new Resource("c"), _ -> throw new NotFound("c")); }))); Sys.println(Resource.log.join("") + Resource.left());
		Sys.println(kind(() -> { var r = new Resource("d"); r.close(); r.close(); }));
		Sys.println(retry(5, i -> i < 3 ? throw "no" + i : i * 10)); Sys.println(kind(() -> retry(2, i -> throw "no" + i))); Sys.println(kind(() -> retry(9, i -> throw new NotFound("p" + i), e -> !Std.isOfType(e, NotFound))));
		for (f in [() -> throw "s", () -> throw 41, () -> throw 2.5, () -> throw [1, 2], () -> throw new haxe.Exception("plain"), () -> {}]) Sys.println(kind(f));
		var n = 0; for (i in 0...5) { try { if (i == 1) continue; if (i == 4) break; if (i == 2) throw "x"; n += i; } catch (_:String) { n += 100; continue; } n += 1000; } Sys.println(n); var a:Array<Int> = null; Sys.println(try a.length catch (e) -1);
		Sys.println(try Std.string(haxe.Json.parse("{bad")) catch (e) "json error");
	}
}
