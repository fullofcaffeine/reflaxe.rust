// repository + generic interfaces + constraints + Option/Result style enums
import haxe.ds.Option;
interface HasId { var id(default, null):Int; }
interface Repo<T:HasId> { function save(x:T):Void; function byId(id:Int):Option<T>; function all():Array<T>; }
enum Result<T, E> { Ok(v:T); Err(e:E); }
class ResultTools { public static function map<A, B, E>(r:Result<A, E>, f:A->B):Result<B, E> return switch r { case Ok(v): Ok(f(v)); case Err(e): Err(e); } public static function or<A, E>(r:Result<A, E>, d:A):A return switch r { case Ok(v): v; case Err(_): d; } public static function then<A, B, E>(r:Result<A, E>, f:A->Result<B, E>):Result<B, E> return switch r { case Ok(v): f(v); case Err(e): Err(e); } }
class User implements HasId { public var id(default, null):Int; public var name:String; public var roles:Array<Role>; public function new(id, name, roles) { this.id = id; this.name = name; this.roles = roles; } public function can(r:Role) return roles.indexOf(r) != -1 || roles.contains(Admin); public function toString() return 'User#$id($name)'; }
enum abstract Role(String) to String { var Admin = "admin"; var Editor = "editor"; var Reader = "reader"; }
class MemoryRepo<T:HasId> implements Repo<T> { final items = new Map<Int, T>(); final order:Array<Int> = []; public function new() {} public function save(x:T) { if (!items.exists(x.id)) order.push(x.id); items.set(x.id, x); } public function byId(id:Int):Option<T> return items.exists(id) ? Some(items.get(id)) : None; public function all() return [for (i in order) items[i]]; }
class LoggingRepo<T:HasId> implements Repo<T> { final inner:Repo<T>; public final log:Array<String> = []; public function new(inner) this.inner = inner; public function save(x:T) { log.push("save " + x.id); inner.save(x); } public function byId(id:Int) { log.push('get $id'); return inner.byId(id); } public function all() return inner.all(); }
class Main { static function find(r:Repo<User>, id:Int):Result<User, String> return switch r.byId(id) { case Some(u): Ok(u); case None: Err('no user $id'); }
	static function main() { var repo = new LoggingRepo(new MemoryRepo<User>()); repo.save(new User(2, "bo", [Reader])); repo.save(new User(1, "al", [Admin])); repo.save(new User(2, "bob", [Editor, Reader]));
		Sys.println(repo.all().map(u -> u.toString()).join(" ")); for (id in [1, 2, 3]) { var r = ResultTools.map(find(repo, id), u -> u.name.toUpperCase()); Sys.println(r); Sys.println(ResultTools.or(r, "?")); }
		var chained = ResultTools.then(find(repo, 2), u -> u.can(Editor) ? Ok(u.roles.length) : Err("denied")); Sys.println(chained); switch find(repo, 1) { case Ok(u) if (u.can(Reader)): Sys.println("admin reads"); case Ok(_) | Err(_): Sys.println("no"); } Sys.println(repo.log.join(",")); } }
