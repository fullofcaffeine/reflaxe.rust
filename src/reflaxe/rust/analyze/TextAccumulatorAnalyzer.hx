package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/** The two source forms of a local that builds text by appending (haxe_rust-ynlj). **/
enum TextAccumulatorKind {
	/** `var s = "literal";` grown with `s += x`. **/
	StringLocal;

	/** `var b = new StringBuf();` grown with `b.add(x)`, `b.addChar(c)`, and `b.addSub(s, pos, ?len)`. **/
	StringBufLocal;
}

/** One local whose appends can write into a growable Rust `String` (haxe_rust-ynlj). **/
typedef TextAccumulatorPlan = {
	var kind:TextAccumulatorKind;
	var local:TVar;

	/** The text the local starts with: the literal for a String, `""` for a StringBuf. **/
	var initialText:String;

	/**
		Index, in the declaring block, of the first statement after the append region. The region is
		every statement from the declaration up to this index; it equals the block length when the
		region runs to the end of the block.
	**/
	var restStart:Int;

	/** Whether any statement from `restStart` on mentions the local, so the text must be converted there. **/
	var restReads:Bool;

	/** Whether a statement from `restStart` on assigns the String local again (its converted binding needs `mut`). **/
	var restWrites:Bool;
}

/** A plan while the compiler lowers the block that declares its local. **/
typedef ActiveTextAccumulator = {
	var plan:TextAccumulatorPlan;

	/** The Rust name of the local (the `String` buffer, and later its converted Haxe String). **/
	var name:String;

	/** Set once lowering has passed the end of the append region. **/
	var converted:Bool;
}

/**
	Finds locals that build text by appending, so that the appends can grow one Rust `String` in place.

	Why
	- A portable Haxe String is shared immutable text (`hxrt::string::HxString`), so `s += x` builds a
	  new String that copies all of `s`. A loop that grows a String this way copies the whole text on
	  every append, which is quadratic. `StringBuf.add` rebuilt its String field the same way.
	- When nothing else can see the text while it grows, appending to one local Rust `String` with
	  `push_str` gives the same result, and the text is converted to a Haxe String once, where the program
	  first reads it.

	What
	- A candidate is declared in a block by `var s = "literal"` (type exactly `String`) or by
	  `var b = new StringBuf()`. A literal start value cannot be null, so no null-to-`"null"` conversion
	  of the accumulated text is needed.
	- The append region is the run of statements that directly follow the declaration in which every use
	  of the local is an append in statement position: `s += x` for a String, `b.add(x)`, `b.addChar(c)`,
	  or `b.addSub(s, pos, ?len)` for a StringBuf. An appended value must not mention the local. Appends
	  may sit in nested blocks, loops (`while`, `do`/`while`, `for`), `if` branches, and `switch` cases
	  that are themselves in statement position. Any other mention (a read, a value-position append, a
	  mention inside `try`, a mention in a loop condition) ends the region before that statement. The
	  region must contain at least one append.
	- After the region, a String local is an ordinary Haxe String again. A StringBuf local may only be
	  read there, through `b.toString()` or `b.length`; any other use (another append, a second name, an
	  argument, a field store, a return of the object) keeps the StringBuf object.
	- A local that any nested function mentions is never a candidate: captured locals may live in shared
	  cells and closures may run at any time. The compiler additionally rejects locals that live in a
	  captured cell and String locals whose Rust type is not the expected String carrier.

	How
	- One forward scan of the declaring block's remaining statements. Uses are judged by their exact
	  typed shape; `TParenthesis` and `TMeta` wrappers are transparent.
	- The plan is consumed by `RustCompiler.compileBlock`, which declares the Rust `String`, lowers the
	  region's appends to `push_str`, and converts the text once at `restStart`. A use the plan did not
	  admit that reaches lowering while the plan is active is an internal compiler error.
**/
class TextAccumulatorAnalyzer {
	static final stringBufAppendMethods = ["add", "addChar", "addSub"];

	/**
		The plan for the declaration `exprs[index]`, or `null` when it is not a text accumulator.

		`blockValueUsed` says whether the block's last statement is its value (a block in value position):
		that statement is then not in statement position, so an append there ends the region and the
		ordinary path produces the value.
	**/
	public static function planAt(exprs:Array<TypedExpr>, index:Int, ?blockValueUsed:Bool = false):Null<TextAccumulatorPlan> {
		if (exprs == null || index < 0 || index >= exprs.length)
			return null;
		var local:Null<TVar> = null;
		var kind:Null<TextAccumulatorKind> = null;
		var initialText = "";
		switch (unwrap(exprs[index]).expr) {
			case TVar(v, init) if (v != null && init != null && !v.capture):
				switch (unwrap(init).expr) {
					case TConst(TString(text)) if (isExactlyString(v.t)):
						local = v;
						kind = StringLocal;
						initialText = text;
					case TNew(classRef, _, []) if (isStringBufClass(classRef.get()) && isStringBufType(v.t)):
						local = v;
						kind = StringBufLocal;
					case _:
				}
			case _:
		}
		if (local == null || kind == null)
			return null;

		var id = local.id;
		var appendCount = 0;

		function isAppend(e:TypedExpr):Bool {
			return switch (kind) {
				case StringLocal: appendedStringValue(e, id) != null;
				case StringBufLocal: stringBufCall(e, id, stringBufAppendMethods) != null;
			}
		}

		function appendArgumentsMention(e:TypedExpr):Bool {
			switch (kind) {
				case StringLocal:
					return mentions(appendedStringValue(e, id), id);
				case StringBufLocal:
					switch (unwrap(e).expr) {
						case TCall(_, args):
							for (arg in args) {
								if (mentions(arg, id))
									return true;
							}
						case _:
					}
					return false;
			}
		}

		// True when every use of the local inside `e` is an admitted append; `statement` says whether `e`
		// itself is in statement position (its value is discarded).
		function appendsOnly(e:TypedExpr, statement:Bool):Bool {
			if (e == null)
				return true;
			switch (e.expr) {
				case TLocal(v):
					return v.id != id;
				case TParenthesis(inner) | TMeta(_, inner):
					return appendsOnly(inner, statement);
				case TBlock(children):
					for (i in 0...children.length) {
						if (!appendsOnly(children[i], statement || i < children.length - 1))
							return false;
					}
					return true;
				case TWhile(condition, body, _):
					return !mentions(condition, id) && appendsOnly(body, true);
				case TFor(_, iterable, body):
					return !mentions(iterable, id) && appendsOnly(body, true);
				case TIf(condition, thenBranch, elseBranch):
					return !mentions(condition, id) && appendsOnly(thenBranch, statement) && appendsOnly(elseBranch, statement);
				case TSwitch(subject, cases, defaultBranch):
					if (mentions(subject, id))
						return false;
					for (c in cases) {
						for (value in c.values) {
							if (mentions(value, id))
								return false;
						}
						if (!appendsOnly(c.expr, statement))
							return false;
					}
					return appendsOnly(defaultBranch, statement);
				case _:
					if (statement && isAppend(e)) {
						if (appendArgumentsMention(e))
							return false;
						appendCount++;
						return true;
					}
					return !mentions(e, id);
			}
		}

		var restStart = index + 1;
		var regionAppends = 0;
		while (restStart < exprs.length) {
			// Appends inside the statement that ends the region do not count.
			appendCount = 0;
			if (!appendsOnly(exprs[restStart], !(blockValueUsed && restStart == exprs.length - 1)))
				break;
			regionAppends += appendCount;
			restStart++;
		}
		if (regionAppends == 0)
			return null;

		var restReads = false;
		var restWrites = false;
		for (i in restStart...exprs.length) {
			var statement = exprs[i];
			if (!mentions(statement, id))
				continue;
			restReads = true;
			if (mentionedInNestedFunction(statement, id))
				return null;
			switch (kind) {
				case StringLocal:
					if (assigns(statement, id))
						restWrites = true;
				case StringBufLocal:
					if (!onlyStringBufReads(statement, id))
						return null;
			}
		}
		return {
			kind: kind,
			local: local,
			initialText: initialText,
			restStart: restStart,
			restReads: restReads,
			restWrites: restWrites
		};
	}

	/** The appended value when `e` is `local += value` on the String local `id`. **/
	public static function appendedStringValue(e:TypedExpr, id:Int):Null<TypedExpr> {
		return switch (unwrap(e).expr) {
			case TBinop(OpAssignOp(OpAdd), lhs, rhs) if (isLocal(lhs, id)): rhs;
			case _: null;
		}
	}

	/**
		The called method's name when `e` calls one of `methods` (or any method when `methods` is null)
		on the StringBuf local `id`.
	**/
	public static function stringBufCall(e:TypedExpr, id:Int, ?methods:Array<String>):Null<String> {
		return switch (unwrap(e).expr) {
			case TCall(callee, _):
				switch (unwrap(callee).expr) {
					case TField(owner, FInstance(classRef, _, fieldRef)) if (isLocal(owner, id) && isStringBufClass(classRef.get())):
						var name = fieldRef.get().name;
						methods == null || methods.indexOf(name) >= 0 ? name : null;
					case _:
						null;
				}
			case _:
				null;
		}
	}

	/** Whether `e` reads the private text field of the StringBuf local `id` (`b.b`, from the inlined `length` getter). **/
	public static function isStringBufTextRead(e:TypedExpr, id:Int):Bool {
		return switch (unwrap(e).expr) {
			case TField(owner, FInstance(classRef, _, fieldRef)): isLocal(owner, id) && isStringBufClass(classRef.get()) && fieldRef.get().name == "b";
			case _: false;
		}
	}

	/** The `StringBuf` class: the top-level std class (reflaxe.rust override in `std/rust/_std/StringBuf.hx`). **/
	public static function isStringBufClass(c:Null<ClassType>):Bool {
		return c != null && c.pack.length == 0 && c.name == "StringBuf" && c.module == "StringBuf";
	}

	static function isStringBufType(t:Type):Bool {
		return switch (followAll(t)) {
			case TInst(classRef, _): isStringBufClass(classRef.get());
			case _: false;
		}
	}

	/** Exactly the core `String` class, through typedefs; `Null<String>` and abstracts do not qualify. **/
	static function isExactlyString(t:Type):Bool {
		return switch (followAll(t)) {
			case TInst(classRef, _):
				var c = classRef.get();
				c.pack.length == 0 && c.name == "String";
			case _:
				false;
		}
	}

	/** Follows monomorphs, lazy types, and typedefs, but not abstracts (so `Null<T>` stays visible). **/
	static function followAll(t:Type):Type {
		var current = t;
		for (_ in 0...64) {
			switch (current) {
				case TMono(ref):
					var bound = ref.get();
					if (bound == null)
						return current;
					current = bound;
				case TLazy(resolve):
					current = resolve();
				case TType(defRef, params):
					var def = defRef.get();
					current = haxe.macro.TypeTools.applyTypeParameters(def.type, def.params, params);
				case _:
					return current;
			}
		}
		return current;
	}

	/** A StringBuf use after the region is admitted only as `b.toString()` or `b.length` (inlined to `b.b.length`). **/
	static function onlyStringBufReads(e:TypedExpr, id:Int):Bool {
		var ok = true;
		function scan(x:TypedExpr):Void {
			if (!ok)
				return;
			switch (unwrap(x).expr) {
				case TLocal(v) if (v.id == id):
					ok = false;
					return;
				case TField(text, FInstance(_, _, fieldRef)) if (fieldRef.get().name == "length" && isStringBufTextRead(text, id)):
					return;
				case TCall(_, []) if (stringBufCall(x, id, ["toString"]) != null):
					return;
				case _:
			}
			TypedExprTools.iter(x, scan);
		}
		scan(e);
		return ok;
	}

	static function assigns(e:TypedExpr, id:Int):Bool {
		var found = false;
		function scan(x:TypedExpr):Void {
			if (found)
				return;
			switch (x.expr) {
				case TBinop(OpAssign | OpAssignOp(_), lhs, _) if (isLocal(lhs, id)):
					found = true;
					return;
				case TUnop(OpIncrement | OpDecrement, _, target) if (isLocal(target, id)):
					found = true;
					return;
				case _:
			}
			TypedExprTools.iter(x, scan);
		}
		scan(e);
		return found;
	}

	static function mentionedInNestedFunction(e:TypedExpr, id:Int):Bool {
		var found = false;
		function scan(x:TypedExpr):Void {
			if (found)
				return;
			switch (x.expr) {
				case TFunction(_):
					if (mentions(x, id))
						found = true;
					return;
				case _:
			}
			TypedExprTools.iter(x, scan);
		}
		scan(e);
		return found;
	}

	/** Whether `e` mentions the local `id` anywhere, including nested functions. **/
	public static function mentionsLocal(e:Null<TypedExpr>, id:Int):Bool {
		return mentions(e, id);
	}

	static function mentions(e:Null<TypedExpr>, id:Int):Bool {
		if (e == null)
			return false;
		var found = false;
		function scan(x:TypedExpr):Void {
			if (found)
				return;
			switch (x.expr) {
				case TLocal(v) if (v.id == id):
					found = true;
					return;
				case TVar(v, _) if (v.id == id):
					found = true;
					return;
				case _:
			}
			TypedExprTools.iter(x, scan);
		}
		scan(e);
		return found;
	}

	static function isLocal(e:TypedExpr, id:Int):Bool {
		return switch (unwrap(e).expr) {
			case TLocal(v): v.id == id;
			case _: false;
		}
	}

	static function unwrap(e:TypedExpr):TypedExpr {
		var current = e;
		while (current != null) {
			switch (current.expr) {
				case TParenthesis(inner) | TMeta(_, inner):
					current = inner;
				case _:
					return current;
			}
		}
		return current;
	}
}
#end
