package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	Lets a local without a value start as null where Rust needs a value and its type has none.

	Why
	- `var out:T; try { out = make(); } catch (e:String) { out = other; }`: Haxe knows that `out` has a value
	  afterwards. In Rust the `try` body is a closure, which can only write a variable that already has one. An
	  `Int` can start as 0, but no value of a type parameter exists here. In metal an interface has none either.

	What
	- `rewrite` turns such a declaration into `var out:Null<T> = null`, and each use of `out` as a `T` into a cast
	  from `Null<T>`. Rust then stores an `Option`.
	- `var button = Std.downcast(view, type)` with `type:Class<T>` has the type `T` in Haxe, but is null for any other
	  view. It becomes a `Null<T>`, and so does each use of it.
	- Only locals change that a `try` body or a nested function assigns, or that a nested function mentions before they
	  have a value (`var dog:Named; var name = () -> dog.name(); dog = new Dog();`), or that it mentions while the
	  function assigns them more than once, because both then share one storage; and only types that `needsNull` names. Every other local keeps its plain Rust declaration.

	How
	- `ExpectedTypeArguments.applyInFunction` calls it, so the analysis and lowering see the same change. The second
	  time there is nothing left to change, because the declaration has a value.
**/
class LateLocals {
	/** Whether no harmless value of a type exists. The compiler answers it, because that depends on the profile. **/
	public static var needsNull:Type->Bool = _ -> false;

	public static function rewrite(body:TypedExpr):Void {
		// How many functions are around each declaration.
		var declared:Map<Int, Int> = [];
		var assigned = new AssignedLocals();
		// The loops around each declaration, the locals that a nested function mentions, and those assigned again.
		var declaredLoops:Map<Int, Int> = [];
		var loops = 0;
		var mentioned:Map<Int, TVar> = [];
		var assignedAgain:Map<Int, Bool> = [];
		// Whether every read of the local finds a value.
		var late:Map<Int, Bool> = [];
		var found = false;
		function collect(expression:TypedExpr, inClosure:Bool, functions:Int):Void {
			switch (expression.expr) {
				case TVar(local, null):
					declared.set(local.id, functions);
					declaredLoops.set(local.id, loops);
				case TVar(local, start) if (isOpenDowncast(start)):
					late.set(local.id, false);
					found = true;
				case TBinop(OpAssign, _.expr => TLocal(local), value) if (declared.exists(local.id)):
					collect(value, inClosure, functions);
					if (inClosure && !late.exists(local.id) && needsNull(local.t)) {
						late.set(local.id, true);
						found = true;
					}
					if (assigned.mayHave(local.id) || loops > declaredLoops.get(local.id))
						assignedAgain.set(local.id, true);
					if (functions > declared.get(local.id))
						mentioned.set(local.id, local);
					assigned.add(local.id);
					return;
				case TLocal(local)
					if (declared.exists(local.id) && functions > declared.get(local.id) && !assigned.has(local.id) && !late.exists(local.id)
						&& needsNull(local.t)):
					late.set(local.id, true);
					found = true;
				case TLocal(local) if (declared.exists(local.id) && functions > declared.get(local.id)):
					mentioned.set(local.id, local);
				case TTry(value, catches):
					assigned.branches([value], false, inner -> collect(inner, true, functions));
					assigned.branches([for (entry in catches) entry.expr], false, inner -> collect(inner, inClosure, functions));
					return;
				case TFunction(fn):
					assigned.branches([fn.expr], false, inner -> collect(inner, true, functions + 1));
					return;
				case TWhile(condition, repeated, _) | TFor(_, condition, repeated):
					loops++;
					collect(condition, inClosure, functions);
					assigned.branches([repeated], false, inner -> collect(inner, inClosure, functions));
					loops--;
					return;
				case _:
			}
			if (!assigned.branch(expression, inner -> collect(inner, inClosure, functions)))
				TypedExprTools.iter(expression, inner -> collect(inner, inClosure, functions));
		}
		collect(body, false, 0);
		for (id => local in mentioned)
			if (assignedAgain.exists(id) && !late.exists(id) && needsNull(local.t)) {
				late.set(id, true);
				found = true;
			}
		if (found)
			change(body, late, true);
	}

	/** `unused`: whether nothing reads the value of `expression`. **/
	static function change(expression:TypedExpr, late:Map<Int, Bool>, unused:Bool):Void {
		function inner(value:Null<TypedExpr>, isUnused:Bool):Void {
			if (value != null)
				change(value, late, isUnused);
		}
		switch (expression.expr) {
			case TVar(local, null) if (late.exists(local.id)):
				var held = nullable(local);
				expression.expr = TVar(held, {expr: TConst(TNull), t: held.t, pos: expression.pos});
			case TVar(local, start) if (late.exists(local.id) && isOpenDowncast(start)):
				inner(start, false);
				expression.expr = TVar(nullable(local), start);
			case TLocal(local) if (late.get(local.id) == false):
				var held = nullable(local);
				expression.expr = TLocal(held);
				expression.t = held.t;
			case TLocal(local) if (late.exists(local.id)):
				readAs(expression, TLocal(nullable(local)));
			case TBinop(OpAssign, target = {expr: TLocal(local)}, value) if (late.exists(local.id)):
				inner(value, false);
				var held = nullable(local);
				var assignment = TBinop(OpAssign, {expr: TLocal(held), t: held.t, pos: target.pos}, value);
				if (unused) {
					expression.expr = assignment;
					expression.t = held.t;
				} else
					readAs(expression, assignment);
			case TBlock(statements):
				for (index => statement in statements)
					inner(statement, unused || index < statements.length - 1);
			case TIf(condition, yes, no):
				inner(condition, false);
				inner(yes, unused);
				inner(no, unused);
			case TWhile(condition, repeated, _):
				inner(condition, false);
				inner(repeated, true);
			case TFor(_, items, repeated):
				inner(items, false);
				inner(repeated, true);
			case TSwitch(subject, cases, otherwise):
				inner(subject, false);
				for (entry in cases) {
					for (value in entry.values)
						inner(value, false);
					inner(entry.expr, unused);
				}
				inner(otherwise, unused);
			case TTry(value, catches):
				inner(value, unused);
				for (entry in catches)
					inner(entry.expr, unused);
			case TParenthesis(value) | TMeta(_, value):
				var before = value.t;
				inner(value, unused);
				// The wrapper has the type of what it holds, which a downcast local changes to `Null<T>`.
				if (value.t != before)
					expression.t = value.t;
			case TCast(value = {expr: TLocal(local)}, null)
				if (late.get(local.id) == false && TypeTools.toString(expression.t) == TypeTools.toString(value.t)):
				inner(value, false);
				expression.t = value.t;
			case TFunction(fn):
				inner(fn.expr, TypeTools.toString(TypeTools.follow(fn.t)) == "Void");
			case _:
				TypedExprTools.iter(expression, value -> inner(value, false));
		}
	}

	/** `Std.downcast(value, type)` where the class is a value and the result is a type parameter. **/
	public static function isOpenDowncast(expression:TypedExpr):Bool
		return switch (expression.expr) {
			case TCall({expr: TField(_, FStatic(stdRef, fieldRef))}, [_, type]):
				stdRef.toString() == "Std" && fieldRef.get().name == "downcast" && !type.expr.match(TTypeExpr(_))
				&& switch (TypeTools.follow(expression.t)) {
					case TInst(_.get().kind => KTypeParameter(_), _): true;
					case _: false;
				}
			case _: false;
		};

	/** Makes `expression` a cast of `held`, which has the type `Null<T>`, to its own type `T`. **/
	static function readAs(expression:TypedExpr, held:TypedExprDef):Void
		expression.expr = TCast({expr: held, t: nullOf(expression.t), pos: expression.pos}, null);

	/** The same local, declared as `Null<T>`. Only the id says which local it is. **/
	static function nullable(local:TVar):TVar
		return {
			id: local.id,
			name: local.name,
			t: nullOf(local.t),
			capture: local.capture,
			extra: local.extra,
			meta: local.meta,
			isStatic: local.isStatic
		};

	static function isNullable(type:Type):Bool
		return switch (type) {
			case TMono(ref) if (ref.get() != null): isNullable(ref.get());
			case TLazy(force): isNullable(force());
			case TType(_, _): isNullable(TypeTools.follow(type, true));
			case TAbstract(abstractRef, [_]): abstractRef.toString() == "Null";
			case _: false;
		};

	public static function nullOf(type:Type):Type
		return if (isNullable(type)) type else switch (Context.getType("Null")) {
			case TAbstract(nullRef, _): TAbstract(nullRef, [type]);
			case _: type;
		};
}
#end
