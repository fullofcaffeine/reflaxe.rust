package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import haxe.macro.TypeTools;
import reflaxe.rust.TypedFieldBodies;

/**
	Finds array fields that an object can store directly as a Rust `Vec` (haxe_rust-bx11).

	Why
	- A Haxe array is a shared value, so a field `items:Array<Int>` holds a handle to a second shared cell.
	  Each `items[i]` then opens the object and the array. When no code can hold a second name for the array,
	  nobody can see the difference if the elements are stored in the object itself.

	What
	- A field qualifies when the class sets it once, to a new array, before any other code of the constructor
	  can use the object, and every use of it is one of: `items[i]`, `items[i] = v`, `items.length`, and the
	  calls in `CALLS`. So the field is never null and never replaced, and its array never leaves the object.
	- `for (x in items)` gives the array a second name, `var _g1 = this.items`. That is allowed when the name
	  has the field's own type and is only used for `_g1[i]` and `_g1.length`: the field is never replaced, so both
	  always mean the same.
	- The object of a use is `this` or a local that the body never assigns again. The index and the value are computed
	  before the object is opened, so `o.items.push({ o = other; 7; })` would change the wrong object.
	- Every other use keeps the shared array.

	How
	- This class reads only the bodies of the class itself. The caller (`RustCompiler.isDirectArrayField`)
	  first makes sure that no other code can reach the field: it is private, has no children that could use
	  it, no `@:access` from elsewhere, and no access by name.
**/
class PrivateArrayFieldAnalyzer {
	/** The array methods that a `Vec` in the object supports. They run no Haxe code. **/
	public static final CALLS = ["push", "pop", "shift", "unshift", "reverse"];

	/** The names of the qualifying fields of `classType`. **/
	public static function analyze(classType:ClassType):Map<String, Bool> {
		var candidates:Map<String, Bool> = [];
		if (classType.isExtern || classType.isInterface || classType.params.length > 0 || classType.constructor == null)
			return candidates;
		for (field in classType.fields.get())
			if (!field.isPublic && isPlainStorage(field) && LocalArrayOwnershipAnalyzer.isPlainArrayType(field.type))
				candidates.set(field.name, true);
		if (!candidates.keys().hasNext())
			return candidates;
		var constructor = classType.constructor.get();
		var body = TypedFieldBodies.read(classType, constructor);
		var set = body == null ? [] : fieldsSetFirst(classType, body);
		for (name in [for (name in candidates.keys()) name])
			if (!set.contains(name))
				candidates.remove(name);
		if (!candidates.keys().hasNext())
			return candidates;
		var walk = new FieldUseWalk(classType, candidates);
		walk.constructorBody(body, set);
		for (field in classType.fields.get().concat(classType.statics.get())) {
			var expression = TypedFieldBodies.read(classType, field);
			if (expression != null)
				walk.body(expression);
		}
		return candidates;
	}

	static function isPlainStorage(field:ClassField):Bool {
		// Haxe itself adds `:value` to a field with an initializer.
		return !Lambda.exists(field.meta.get(), entry -> entry.name != ":value") && switch (field.kind) {
			case FVar(AccNormal, AccNormal | AccNo | AccNever | AccCtor): true;
			case _: false;
		};
	}

	/** The fields that the constructor sets to a new array in its first statements, before other code sees the object. **/
	static function fieldsSetFirst(classType:ClassType, body:TypedExpr):Array<String> {
		var found:Array<String> = [];
		var statements = switch (body.expr) {
			case TFunction({expr: {expr: TBlock(statements)}}): statements;
			case _: [];
		};
		for (statement in statements)
			switch (unwrap(statement).expr) {
				case TBinop(OpAssign, target, value):
					var written = switch (unwrap(target).expr) {
						case TField(object, FInstance(_, _, field)) if (unwrap(object).expr.match(TConst(TThis))): field.get().name;
						case _: null;
					};
					if (written == null || mentionsThis(value))
						return found;
					if (isNewArray(value) && !found.contains(written))
						found.push(written);
				case _:
					return found;
			}
		return found;
	}

	/** `[]`, `[a, b]` or `new Array()`. **/
	public static function isNewArray(value:TypedExpr):Bool {
		return switch (unwrap(value).expr) {
			case TArrayDecl(_): true;
			case TNew(classRef, _, []): classRef.get().pack.length == 0 && classRef.get().name == "Array";
			case _: false;
		};
	}

	static function mentionsThis(expression:TypedExpr):Bool {
		var found = false;
		function visit(e:TypedExpr):Void {
			if (e.expr.match(TConst(TThis | TSuper)))
				found = true;
			if (!found)
				TypedExprTools.iter(e, visit);
		}
		visit(expression);
		return found;
	}

	public static function unwrap(e:TypedExpr):TypedExpr {
		return switch (e.expr) {
			case TParenthesis(inner) | TMeta(_, inner): unwrap(inner);
			case _: e;
		};
	}
}

/** Removes each field from `fields` that a body uses in a way that needs a shared array. **/
private class FieldUseWalk {
	final owner:ClassType;
	final fields:Map<String, Bool>;

	/** The loop names of the arrays: variable id to field name and the function depth of the declaration. **/
	var names:Map<Int, {field:String, depth:Int}> = [];

	/** The locals that the current body assigns after their declaration, by variable id. **/
	var assigned:Map<Int, Bool> = [];

	public function new(owner:ClassType, fields:Map<String, Bool>) {
		this.owner = owner;
		this.fields = fields;
	}

	/** The constructor, whose first assignment of each field in `set` creates its array. **/
	public function constructorBody(body:TypedExpr, set:Array<String>):Void {
		var first = set.copy();
		collectAssigned(body);
		switch (body.expr) {
			case TFunction({expr: {expr: TBlock(statements)}}):
				for (statement in statements)
					switch (PrivateArrayFieldAnalyzer.unwrap(statement).expr) {
						case TBinop(OpAssign, target, value) if (first.remove(fieldOf(target))):
							visit(value, 1);
						case _:
							visit(statement, 1);
					}
			case _:
				visit(body, 0);
		}
	}

	public function body(expression:TypedExpr):Void {
		collectAssigned(expression);
		visit(expression, 0);
	}

	function collectAssigned(expression:TypedExpr):Void {
		assigned = [];
		function collect(e:TypedExpr):Void {
			switch (e.expr) {
				case TBinop(OpAssign | OpAssignOp(_), target, _):
					switch (PrivateArrayFieldAnalyzer.unwrap(target).expr) {
						case TLocal(local): assigned.set(local.id, true);
						case _:
					}
				case _:
			}
			TypedExprTools.iter(e, collect);
		}
		collect(expression);
	}

	/** The candidate field that `e` reads directly, as in `this.items` or `other.items`. **/
	function fieldOf(e:TypedExpr):Null<String> {
		return switch (PrivateArrayFieldAnalyzer.unwrap(e).expr) {
			case TField(_, FInstance(classRef, _, field)) if (classRef.get().name == owner.name
				&& classRef.get().module == owner.module && fields.exists(field.get().name)): field.get().name;
			case _: null;
		};
	}

	/**
		Checks the object of the field read `e`: only `this` or a local that keeps its object, so that nothing changes
		between finding the object and changing its array. A nested function must not use a loop name.
	**/
	function visitObject(e:TypedExpr, depth:Int):Void {
		switch (PrivateArrayFieldAnalyzer.unwrap(e).expr) {
			case TField(object, _):
				var keepsObject = switch (PrivateArrayFieldAnalyzer.unwrap(object).expr) {
					case TConst(TThis): true;
					case TLocal(local): !assigned.exists(local.id);
					case _: false;
				};
				if (!keepsObject)
					fields.remove(fieldOf(e));
				visit(object, depth);
			case TLocal(local) if (names.get(local.id).depth != depth): fields.remove(names.get(local.id).field);
			case _:
		}
	}

	function isLoopName(e:TypedExpr):Bool
		return switch (PrivateArrayFieldAnalyzer.unwrap(e).expr) {
			case TLocal(local): names.exists(local.id);
			case _: false;
		}

	function visit(e:TypedExpr, depth:Int):Void {
		switch (e.expr) {
			case TArray(array, index) if (fieldOf(array) != null || isLoopName(array)):
				visitObject(array, depth);
				visit(index, depth);
			case TBinop(OpAssign, {expr: TArray(array, index)}, value) if (fieldOf(array) != null):
				visitObject(array, depth);
				visit(index, depth);
				visit(value, depth);
			case TBinop(OpAssign | OpAssignOp(_), target, value) if (writesElementOrLength(target)):
				rejectIn(target);
				visit(value, depth);
			case TUnop(OpIncrement | OpDecrement, _, target) if (writesElementOrLength(target)):
				rejectIn(target);
			case TField(array, FInstance(_, _, field)) if ((fieldOf(array) != null || isLoopName(array)) && field.get().name == "length"):
				visitObject(array, depth);
			case TCall({expr: TField(array, FInstance(_, _, method))}, args)
				if (fieldOf(array) != null && PrivateArrayFieldAnalyzer.CALLS.contains(method.get().name)):
				visitObject(array, depth);
				for (argument in args)
					visit(argument, depth);
			case TVar(local, value) if (value != null && fieldOf(value) != null && isThisField(value) && sameType(local.t, value.t)):
				names.set(local.id, {field: fieldOf(value), depth: depth});
			case TLocal(local) if (names.exists(local.id)):
				fields.remove(names.get(local.id).field);
			case TField(object, _) if (fieldOf(e) != null):
				fields.remove(fieldOf(e));
				visit(object, depth);
			// `Reflect.field(this, "items")` names the field in a text.
			case TConst(TString(text)):
				fields.remove(text);
			case TFunction(nested):
				visit(nested.expr, depth + 1);
			case _:
				TypedExprTools.iter(e, child -> visit(child, depth));
		}
	}

	/** Haxe lets `var a:Array<Null<Int>> = items` and `var d:Dynamic = items` share the array under another type. **/ // dynamic-usage-guard: allow doc text names a Haxe type
	static function sameType(left:Type, right:Type):Bool
		return TypeTools.toString(TypeTools.follow(left)) == TypeTools.toString(TypeTools.follow(right));

	static function isThisField(e:TypedExpr):Bool
		return switch (PrivateArrayFieldAnalyzer.unwrap(e).expr) {
			case TField(object, _): PrivateArrayFieldAnalyzer.unwrap(object).expr.match(TConst(TThis));
			case _: false;
		}

	/** Whether the written place is an element or the length of a candidate or of a loop name. **/
	function writesElementOrLength(target:TypedExpr):Bool
		return switch (PrivateArrayFieldAnalyzer.unwrap(target).expr) {
			case TArray(array, _) | TField(array, _): fieldOf(array) != null || isLoopName(array);
			case _: false;
		}

	/** Rejects every candidate that `e` mentions. **/
	function rejectIn(e:TypedExpr):Void {
		if (fieldOf(e) != null)
			fields.remove(fieldOf(e));
		switch (e.expr) {
			case TLocal(local) if (names.exists(local.id)): fields.remove(names.get(local.id).field);
			case _: TypedExprTools.iter(e, rejectIn);
		}
	}
}
#end
