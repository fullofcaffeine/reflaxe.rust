package reflaxe.rust;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.rust.RustDiagnostic;
import reflaxe.rust.analyze.ExpectedTypeArguments;
import reflaxe.rust.analyze.OpenMapValue;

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
	- Before `start()`, `readDirect` and `checkTypedClasses` bound Haxe's encoder; see `bounded`
	  (haxe_rust-iuze).
**/
class TypedFieldBodies {
	static var bodies:Null<Map<String, Null<TypedExpr>>> = null;

	/** Drops every kept body and stops keeping new ones (compiler construction and compilation end). **/
	public static function reset():Void {
		bodies = null;
		checkedClasses = [];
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
		OpenMapValue.bindIn(body);
		ExpectedTypeArguments.applyIn(body);
		CompilePhaseTimes.add("typed body decode", started);
		cache.set(key, body);
		return body;
	}

	/**
		Reads one field's body without keeping it: bounded before `start()`, plain after it.
		Read bodies in an `onAfterTyping` callback through this function, never with `field.expr()`.
	**/
	public static function readDirect(field:ClassField):Null<TypedExpr> {
		if (bodies != null)
			return field.expr();
		return bounded(() -> field.expr(), () -> "the typed body of `" + field.name + "`", field.pos);
	}

	/**
		Reads every class declaration in `moduleTypes` once under the bound. Call it first in every
		`onAfterTyping` callback, before any `ref.get()` on a class.

		Why: Haxe's macro API encodes a class's static initializer (`__init__`) on every `ref.get()`, not
		lazily like `field.expr()`, so the recursion `readDirect` guards against also hangs there. A class
		read once without overflow is safe for the rest of the compilation; later calls only look it up.
	**/
	public static function checkTypedClasses(moduleTypes:Null<Array<ModuleType>>):Void {
		if (bodies != null || moduleTypes == null)
			return;
		var pending:Array<Ref<ClassType>> = [];
		for (moduleType in moduleTypes)
			switch (moduleType) {
				case TClassDecl(ref) if (!checkedClasses.exists(ref.toString())):
					pending.push(ref);
				default:
			}
		if (pending.length == 0)
			return;
		var current = "";
		bounded(() -> {
			for (ref in pending) {
				current = ref.toString();
				ref.get();
				checkedClasses.set(current, true);
			}
			return true;
		}, () -> "the typed declaration of class `" + current + "` (its static initializer)", Context.currentPos());
	}

	/** Classes `checkTypedClasses` has read in this compilation, by type path. **/
	static var checkedClasses:Map<String, Bool> = [];

	/**
		OCaml stack limit for a bounded read, in words (2 MiB on a 64-bit host). Haxe's encoder recurses
		once per level of expression nesting: bodies nested 10,000 levels deep, a 20,000-term `+` chain, a
		20,000-element array literal and a 5,000-case switch all stay below it.
	**/
	static inline final boundedReadStackWords = 256 * 1024;

	/**
		Runs `read`, a macro API call that encodes typed expressions, under a small OCaml stack limit, and
		stops the compile with `HXRS-TYPED-BODY-UNREADABLE` if the encoder overflows it.

		Why (haxe_rust-iuze)
		- Haxe 4.3 reports some typing errors and keeps typing; it stops only after the `onAfterTyping`
		  callbacks. An inline local function that calls itself is one: its variable keeps the function as
		  the body to inline, and that body uses the variable again. Haxe's macro encoder copies the
		  variable's inline body each time it meets the variable, so reading the enclosing body recursed
		  without end. With OCaml 5's default 1 GiB stack limit the compile ran for minutes.
		- Haxe has no macro API that says whether typing errors were reported, and the compiler reads
		  bodies in `onAfterTyping` because Haxe's filters change them afterwards.
		What
		- The limit applies only while `read` runs, and only before `start()`. Reflaxe compiles in
		  `onAfterGenerate`, which Haxe reaches only without errors, so later reads are plain.
		- Haxe's interpreter turns an OCaml stack overflow inside a `try` block into a catchable
		  `Stack overflow` value. The diagnostic follows Haxe's own messages, which name the cause.
		How
		- The previous limit is restored before anything else, including the diagnostic: `fatalError`
		  raises an error Haxe code cannot catch, and the limit is global to the process, so a compile
		  server would otherwise keep it for every later request.
		- OCaml lets the stack grow to the larger of its current allocation and the limit, and stacks do not
		  shrink. Call this only from shallow code such as an `onAfterTyping` callback, not from deep
		  recursion, where little room may be left.
		- OCaml 4 native builds ignore the limit; where OCaml detects a system stack overflow, the same
		  `catch` reports it.
	**/
	static function bounded<T>(read:() -> T, describe:() -> String, pos:haxe.macro.Expr.Position):T {
		#if eval
		var control = eval.vm.Gc.get();
		var previousLimit = control.stack_limit;
		var lowered = previousLimit > boundedReadStackWords;
		if (lowered) {
			control.stack_limit = boundedReadStackWords;
			eval.vm.Gc.set(control);
		}
		var result:Null<T> = null;
		var failure:Null<haxe.Exception> = null;
		try {
			result = read();
		} catch (caught:haxe.Exception) {
			failure = caught;
		}
		if (lowered) {
			control.stack_limit = previousLimit;
			eval.vm.Gc.set(control);
		}
		if (failure != null) {
			if (failure.message != "Stack overflow")
				throw failure;
			Context.fatalError(RustDiagnostic.message(RustDiagnosticId.TypedBodyUnreadable,
				"Haxe could not provide " + describe() + ": its macro API nested too deeply or recursed without end. "
				+ "Haxe 4.3 recurses without end for an inline local function that calls itself, which Haxe reports "
				+ "above as \"Inline function cannot be recursive\". Fix the errors reported above."),
				pos);
		}
		return result;
		#else
		return read();
		#end
	}

	static function bodyKey(owner:ClassType, field:ClassField):String {
		var ownerPos = Context.getPosInfos(owner.pos);
		var fieldPos = Context.getPosInfos(field.pos);
		return owner.module + "|" + owner.name + "|" + ownerPos.file + ":" + ownerPos.min + "|" + field.name + "|" + fieldPos.file + ":"
			+ fieldPos.min + "-" + fieldPos.max;
	}
}
#end
