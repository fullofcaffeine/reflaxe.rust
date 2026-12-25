package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.rust.analyze.GenericNeedAnalyzer.GenericNeed;
import reflaxe.rust.analyze.GenericNeedAnalyzer.GenericNeedSeed;

/** The local values that one path through a body has already taken. **/
private typedef TakenLocals = Map<Int, Bool>;

/**
	Finds the values of a method's own type parameters that its body takes more than once (haxe_rust-0ie2).

	Why
	- A Haxe value stays usable after it is passed on. A Rust value moves, so a second read needs a copy,
	  and `T` can only be copied when the function declares `T: Clone`. Callers need the bound too, so the
	  result is a `GenericNeed.Clone` seed that `GenericNeedAnalyzer` carries through generic calls.
	- The bound is added only where it is used: `function id<T>(v:T) return v` stays `fn id<T>(v: T) -> T`.

	What
	- Looks at locals and parameters of type `T` or `Null<T>`, where `T` belongs to the method. A class's
	  own parameters always have `Clone`.
	- Reading an element of an `Array<T>`, iterating over it, or calling a method that copies elements needs
	  the same bound, because the array keeps its elements (haxe_rust-q7m8).
	- An enum value that holds a `T`, such as an `Option<T>`, counts as such a value too. Reading a part of a
	  recursive enum (`Node(left, value, right)` of a `Tree<T>`) copies it out of its shared pointer, which
	  needs the same bound (haxe_rust-eepm).
	- A read takes the value unless it only looks at it: a comparison, the receiver of a field or method, or
	  a conversion to `rust.Ref` or `rust.MutRef`.

	How
	- Follows the body once in evaluation order. Branches start from the same state and are joined after,
	  and a branch that returns or throws adds nothing to what follows it.
	- A read in a loop or function literal can run again, so there one read of a value declared outside
	  counts as several. A new assignment gives the local a fresh value.
**/
class GenericReuseAnalyzer {
	/** The `Array` methods that copy elements out of the array. **/
	static final COPYING_ARRAY_METHODS = ["concat", "copy", "slice", "iterator", "keyValueIterator", "map", "filter", "sort", "resize"];

	/** The `Clone` seeds of `body`, for a field that declares `parameters`. **/
	public static function seedsOf(parameters:Array<TypeParameter>, body:TypedExpr):Array<GenericNeedSeed> {
		var own:Map<String, Bool> = [];
		for (parameter in parameters) {
			var classType = GenericNeedAnalyzer.openParameter(parameter.t);
			if (classType != null)
				own.set(GenericNeedAnalyzer.parameterId(classType), true);
		}
		var seeds:Array<GenericNeedSeed> = [];
		var seeded:Map<String, Bool> = [];
		var declaredAt:Map<Int, Int> = [];
		// A `try` body is a Rust closure, which takes a value for good even on a path that returns.
		var tryDepth = 0;

		function ownParameter(type:Type):Null<ClassType> {
			var parameter = GenericNeedAnalyzer.openParameter(withoutNull(type));
			return parameter != null && own.exists(GenericNeedAnalyzer.parameterId(parameter)) ? parameter : null;
		}

		/** Whether a value of `type` is, or directly holds, a value of an own parameter. **/
		function holdsOwn(type:Type):Bool {
			if (ownParameter(type) != null)
				return true;
			return switch (TypeTools.follow(withoutNull(type))) {
				case TEnum(_, arguments): Lambda.exists(arguments, holdsOwn);
				case _: false;
			};
		}

		function addSeeds(type:Type, pos:haxe.macro.Expr.Position):Void {
			for (seed in GenericNeedAnalyzer.needSeedsOf(type, GenericNeed.Clone, pos))
				if (own.exists(seed.parameter) && !seeded.exists(seed.parameter)) {
					seeded.set(seed.parameter, true);
					seeds.push(seed);
				}
		}

		// `depth` counts the loops and function literals around an expression.
		function walk(expression:Null<TypedExpr>, taken:TakenLocals, depth:Int, takes:Bool):Void {
			if (expression == null)
				return;
			function each(part:TypedExpr):Void
				walk(part, taken, depth, true);
			function branch(part:Null<TypedExpr>, start:TakenLocals, branchTakes:Bool):TakenLocals {
				var after = start.copy();
				walk(part, after, depth, branchTakes);
				return tryDepth == 0 && part != null && TypedExprControlFlow.stopsFollowingStatements(part) ? [] : after;
			}
			function join(branches:Array<TakenLocals>):Void {
				for (other in branches)
					for (id in other.keys())
						taken.set(id, true);
			}
			switch (expression.expr) {
				case TLocal(local):
					if (!takes || !holdsOwn(local.t))
						return;
					var declared = declaredAt.exists(local.id) ? declaredAt.get(local.id) : 0;
					if (taken.exists(local.id) || depth > declared)
						addSeeds(local.t, expression.pos);
					taken.set(local.id, true);
				case TParenthesis(inner) | TMeta(_, inner):
					walk(inner, taken, depth, takes);
				case TCast(inner, _):
					walk(inner, taken, depth, takes && !isRustBorrow(expression.t));
				case TEnumParameter(subject, constructor, index):
					switch [TypeTools.follow(subject.t), TypeTools.follow(constructor.type)] {
						case [TEnum(enumRef, _), TFun(declared, _)] if (index < declared.length && holdsEnum(declared[index].t, enumRef, [])):
							addSeeds(subject.t, expression.pos);
						case _:
					}
					walk(subject, taken, depth, false);
				case TArray(array, _):
					if (GenericNeedAnalyzer.arrayElement(array.t) != null)
						addSeeds(array.t, expression.pos);
					TypedExprTools.iter(expression, each);
				case TCall({expr: TField(array, FInstance(_, _, fieldRef))}, _)
					if (COPYING_ARRAY_METHODS.contains(fieldRef.get().name) && GenericNeedAnalyzer.arrayElement(array.t) != null):
					addSeeds(array.t, expression.pos);
					TypedExprTools.iter(expression, each);
				case TCall({expr: TField(_, FStatic(_, fieldRef))}, [value]) if (fieldRef.get().name == "fromValue" && isRustBorrow(expression.t)):
					walk(value, taken, depth, false);
				case TVar(local, value):
					walk(value, taken, depth, true);
					declaredAt.set(local.id, depth);
				case TBinop(OpEq | OpNotEq, left, right):
					walk(left, taken, depth, false);
					walk(right, taken, depth, false);
				case TBinop(OpAssign, {expr: TLocal(local)}, value):
					walk(value, taken, depth, true);
					taken.remove(local.id);
				case TField(receiver, _):
					walk(receiver, taken, depth, false);
				case TIf(condition, thenExpression, elseExpression):
					walk(condition, taken, depth, true);
					var start = taken.copy();
					join([branch(thenExpression, start, takes), branch(elseExpression, start, takes)]);
				case TSwitch(subject, cases, defaultExpression):
					walk(subject, taken, depth, true);
					var start = taken.copy();
					var branches = [for (entry in cases) branch(entry.expr, start, takes)];
					branches.push(branch(defaultExpression, start, takes));
					join(branches);
				case TTry(tryBody, catches):
					tryDepth++;
					walk(tryBody, taken, depth, takes);
					tryDepth--;
					var start = taken.copy();
					join([
						for (handler in catches) {
							declaredAt.set(handler.v.id, depth);
							branch(handler.expr, start, takes);
						}
					]);
				case TWhile(condition, loopBody, _):
					walk(condition, taken, depth + 1, true);
					walk(loopBody, taken, depth + 1, true);
				case TFor(local, iterated, loopBody):
					walk(iterated, taken, depth, true);
					if (GenericNeedAnalyzer.arrayElement(iterated.t) != null)
						addSeeds(iterated.t, expression.pos);
					declaredAt.set(local.id, depth + 1);
					walk(loopBody, taken, depth + 1, true);
				case TFunction(fn):
					for (arg in fn.args)
						declaredAt.set(arg.v.id, depth + 1);
					// The literal runs later: what it takes does not order with the statements around it.
					walk(fn.expr, taken, depth + 1, true);
				case TBlock(statements):
					for (index in 0...statements.length)
						walk(statements[index], taken, depth, index < statements.length - 1 || takes);
				case _:
					TypedExprTools.iter(expression, each);
			}
		}
		switch (body.expr) {
			case TFunction(fn): walk(fn.expr, [], 0, true);
			case _: walk(body, [], 0, true);
		}
		return seeds;
	}

	/** Whether a value of `type` can hold a value of the enum `wanted` without an array or object between. **/
	static function holdsEnum(type:Type, wanted:Ref<EnumType>, seen:Array<String>):Bool {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TEnum(enumRef, arguments):
				var name = enumRef.toString();
				if (name == wanted.toString())
					return true;
				if (Lambda.exists(arguments, argument -> holdsEnum(argument, wanted, seen)))
					return true;
				if (seen.contains(name))
					return false;
				seen.push(name);
				Lambda.exists(enumRef.get().constructs, constructor -> switch (TypeTools.follow(constructor.type)) {
					case TFun(declared, _): Lambda.exists(declared, argument -> holdsEnum(argument.t, wanted, seen));
					case _: false;
				});
			case _: false;
		};
	}

	static function withoutNull(type:Type):Type {
		return switch (type) {
			case TLazy(force): withoutNull(force());
			case TAbstract(abstractRef, [inner]) if (abstractRef.get().pack.length == 0 && abstractRef.get().name == "Null"): withoutNull(inner);
			case _: type;
		};
	}

	static function isRustBorrow(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, _):
				var abstractType = abstractRef.get();
				abstractType.pack.join(".") == "rust" && (abstractType.name == "Ref" || abstractType.name == "MutRef");
			case _: false;
		};
	}
}
#end
