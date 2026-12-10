package reflaxe.rust;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;

/**
	One typed body per class field, shared by the compiler's read-only passes in one compilation.

	Why
	- `ClassField.expr()` builds a new copy of a field's whole typed body in Haxe's macro interpreter.
	  About eight whole-program passes (analyzers, registry and metadata scans) each read every body:
	  about 5,400 repeat reads and 1 s of CPU on a large program (haxe_rust-8r8a).

	What
	- `read(owner, field)` returns the body that the first pass read. Callers must not change the tree.
	- Haxe's filters still rewrite bodies after typing, so nothing is kept before `start()`, which the
	  compiler calls at `onCompileStart`. Before it, and after `reset()`, `read` reads the field directly.
	- Reflaxe's own compile path reads bodies itself and may transform them; it does not use this cache.

	How
	- The key names the owner (module, name, position) and the field (name, position). A field does not
	  know its owner, and macro-built fields can share a position.
	- A read that throws is not kept, so each caller sees the same exception as before.
	- `-D reflaxe_rust_phase_times` adds the decodes up as `typed body decode` (kept) and
	  `typed body decode (not kept)`, so a report shows which share of a request goes to decoding.
**/
class TypedFieldBodies {
	static var bodies:Null<Map<String, Null<TypedExpr>>> = null;

	/** Drops every kept body and stops keeping new ones (compiler construction and compilation end). **/
	public static function reset():Void {
		bodies = null;
	}

	/** Starts keeping bodies; called once Haxe has finished rewriting them. **/
	public static function start():Void {
		bodies = [];
	}

	public static function read(owner:Null<ClassType>, field:ClassField):Null<TypedExpr> {
		var cache = bodies;
		var started = CompilePhaseTimes.start();
		if (cache == null || owner == null) {
			var direct = field.expr();
			CompilePhaseTimes.add("typed body decode (not kept)", started);
			return direct;
		}
		var key = bodyKey(owner, field);
		if (cache.exists(key))
			return cache.get(key);
		var body = field.expr();
		CompilePhaseTimes.add("typed body decode", started);
		cache.set(key, body);
		return body;
	}

	static function bodyKey(owner:ClassType, field:ClassField):String {
		var ownerPos = Context.getPosInfos(owner.pos);
		var fieldPos = Context.getPosInfos(field.pos);
		return owner.module + "|" + owner.name + "|" + ownerPos.file + ":" + ownerPos.min + "|" + field.name + "|" + fieldPos.file + ":"
			+ fieldPos.min + "-" + fieldPos.max;
	}
}
#end
