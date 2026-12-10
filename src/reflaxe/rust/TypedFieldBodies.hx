package reflaxe.rust;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.rust.RustDiagnostic;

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
	- Before `start()`, every read is bounded; see `readBounded` (haxe_rust-iuze).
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
			var direct = readDirect(field);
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

	/**
		Reads one field's body without keeping it: bounded before `start()`, plain after it.
		Read bodies in an `onAfterTyping` callback through this function, never with `field.expr()`.
	**/
	public static function readDirect(field:ClassField):Null<TypedExpr> {
		return bodies == null ? readBounded(field) : field.expr();
	}

	/**
		OCaml stack limit for a read before `start()`, in words (2 MiB on a 64-bit host). Haxe's encoder
		recurses once per level of expression nesting, so ordinary bodies stay far below it.
	**/
	static inline final boundedReadStackWords = 256 * 1024;

	/**
		Reads `field.expr()` under a small OCaml stack limit, and stops the compile with
		`HXRS-TYPED-BODY-UNREADABLE` at the field if the read overflows it.

		Why (haxe_rust-iuze)
		- Haxe 4.3 reports some typing errors and keeps typing; it stops only after the `onAfterTyping`
		  callbacks. An inline local function that calls itself is one: its variable keeps the function as
		  the body to inline, and that body uses the variable again. Haxe's macro encoder copies the
		  variable's inline body each time it meets the variable, so `field.expr()` on the enclosing field
		  recursed without end. With OCaml 5's default 1 GiB stack limit the compile ran for minutes.
		- Haxe has no macro API that says whether typing errors were reported, and the compiler reads
		  bodies in `onAfterTyping` because Haxe's filters change them afterwards.
		What
		- The limit applies only while Haxe encodes the body, and only before `start()`. Reflaxe compiles
		  in `onAfterGenerate`, which Haxe reaches only without errors, so later reads are plain.
		- Haxe's interpreter turns an OCaml stack overflow inside a `try` block into a catchable
		  `Stack overflow` value. The diagnostic follows Haxe's own messages, which name the cause.
		How
		- OCaml raises the limit to the stack already in use, so the bound is headroom above the caller.
		  On OCaml 4 native builds the limit has no effect, and the system stack overflows instead; the
		  same `catch` reports it.
	**/
	static function readBounded(field:ClassField):Null<TypedExpr> {
		#if eval
		var control = eval.vm.Gc.get();
		var previousLimit = control.stack_limit;
		if (previousLimit <= boundedReadStackWords)
			return readReportingOverflow(field);
		control.stack_limit = boundedReadStackWords;
		eval.vm.Gc.set(control);
		var body = try readReportingOverflow(field) catch (failure:haxe.Exception) {
			control.stack_limit = previousLimit;
			eval.vm.Gc.set(control);
			throw failure;
		}
		control.stack_limit = previousLimit;
		eval.vm.Gc.set(control);
		return body;
		#else
		return field.expr();
		#end
	}

	static function readReportingOverflow(field:ClassField):Null<TypedExpr> {
		var overflowed = false;
		var body:Null<TypedExpr> = null;
		try {
			body = field.expr();
		} catch (failure:haxe.Exception) {
			if (failure.message != "Stack overflow")
				throw failure;
			overflowed = true;
		}
		if (overflowed)
			Context.fatalError(RustDiagnostic.message(RustDiagnosticId.TypedBodyUnreadable,
				"Haxe could not provide the typed body of `" + field.name + "`: its macro API recursed without end. "
				+ "Haxe 4.3 does this for an inline local function that calls itself, which Haxe reports above as "
				+ "\"Inline function cannot be recursive\". Fix the errors reported above."),
				field.pos);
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
