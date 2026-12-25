interface Repo<T> { function save(x:T):Void; function all():Array<T>; }
class Memory<T> implements Repo<T> { final items:Array<T> = []; public function new() {} public function save(x:T) items.push(x); public function all() return items; }
class Logging<T> implements Repo<T> { final inner:Repo<T>; public var n = 0; public function new(inner:Repo<T>) this.inner = inner; public function save(x:T) { n++; inner.save(x); } public function all() return inner.all(); }
class Main { static function fill(r:Repo<Int>) { r.save(1); r.save(2); }
	static function main() { var r = new Logging(new Memory<Int>()); fill(r); Sys.println(r.all()); Sys.println(r.n); var q:Repo<String> = new Logging(new Memory()); q.save("a"); Sys.println(q.all().length); var w = new Logging<Int>(r); w.save(4); Sys.println(r.n + w.n); var h = new Holder(new Fixed("v")); Sys.println(h.b.value()); Sys.println(h.f == null); var k = new Holder<Int>(new Fixed(3), new Memory()); k.f.save(9); Sys.println(k.f.all()); Sys.println(k.b.value()); } }
class Base<T> { public function new() {} public function value():Null<T> return null; }
class Fixed<T> extends Base<T> { final v:T; public function new(v:T) { super(); this.v = v; } override public function value():Null<T> return v; }
class Holder<T> { public final b:Base<T>; public final f:Null<Repo<T>>; public function new(b:Base<T>, ?f:Repo<T>) { this.b = b; this.f = f; } }
