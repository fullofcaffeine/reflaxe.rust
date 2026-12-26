package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	Gives a generic call the type arguments that the place around it asks for.

	Why
	- `static function parse(s:String):Result<Int> { var n = Std.parseInt(s); return Result.ok(n); }`: Haxe takes `T`
	  from the argument, so it types the call as `Result<Null<Int>>` and accepts that as `Result<Int>`. Rust has two
	  different types there, and an object cannot be converted after it is made.
	What
	- `applyIn(body)` changes such a call or `new` in place: `T` becomes `Int`, and lowering then converts the argument
	  `n` from `Null<Int>` to `Int`, as for any other `Int` parameter. A null there throws `Null Access`.
	- Only a type argument that differs by `Null` alone changes, and only when every argument that mentions the
	  parameter has exactly its type. `new Cell(() -> Std.parseInt(s))` keeps its error, because the null would come
	  later, from inside the callback. Arrays are left out: they have their own conversion.
	How
	- Both the analysis and lowering read their own copy of a body, so both call `applyIn`. It finds nothing to change
	  the second time.
**/
class ExpectedTypeArguments {
	/** Adjusts every call in a function. Any other expression is left alone, because lowering never passes it here. **/
	public static function applyIn(body:Null<TypedExpr>):Void {
		switch (body == null ? null : body.expr) {
			case TFunction(fn):
				applyInFunction(fn.expr, fn.t);
			case _:
		}
	}

	/** `applyIn` for the inside of a function that returns `result`. **/
	public static function applyInFunction(body:Null<TypedExpr>, result:Null<Type>):Void {
		if (body != null) {
			ArrayPairLoop.separate(body);
			LateLocals.rewrite(body);
			visit(body, null, result);
		}
	}

	/**
		`Std.downcast(view, type)` with the class in a variable becomes
		`Std.isOfType(view, type) ? cast view : null`: Rust needs the class by name to convert an object,
		but can compare type ids at run time.
	**/
	static function testBeforeDowncast(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TCall({expr: TField(std, FStatic(stdRef, fieldRef)), pos: pos}, [value, type])
				if (stdRef.toString() == "Std" && fieldRef.get().name == "downcast" && !type.expr.match(TTypeExpr(_))
					&& RustStructMutation.isSideEffectFree(value) && RustStructMutation.isSideEffectFree(type)):
				if (LateLocals.isOpenDowncast(expression))
					expression.t = LateLocals.nullOf(expression.t);
				for (index => field in stdRef.get().statics.get())
					if (field.name == "isOfType") {
						var test = {expr: TField(std, FStatic(stdRef, fieldAt(stdRef, index))), t: field.type, pos: pos};
						var bool = Context.getType("Bool");
						expression.expr = TIf({expr: TCall(test, [value, type]), t: bool, pos: expression.pos},
							{expr: TCast(value, null), t: expression.t, pos: expression.pos}, {expr: TConst(TNull), t: expression.t, pos: expression.pos});
					}
			case _:
		}
	}

	static function fieldAt(owner:Ref<ClassType>, index:Int):Ref<ClassField>
		return {get: () -> owner.get().statics.get()[index], toString: () -> owner.toString()};

	static function visit(expression:TypedExpr, expected:Null<Type>, result:Null<Type>):Void {
		function inner(value:Null<TypedExpr>, wanted:Null<Type>):Void {
			if (value != null)
				visit(value, wanted, result);
		}
		function given(arguments:Array<TypedExpr>, callee:Type):Void {
			var parameters = switch (TypeTools.follow(callee)) {
				case TFun(found, _): found;
				case _: [];
			};
			for (index => argument in arguments)
				inner(argument, index < parameters.length ? parameters[index].t : null);
		}
		testBeforeDowncast(expression);
		switch (expression.expr) {
			case TReturn(value):
				inner(value, result);
			case TVar(variable, value):
				inner(value, variable.t);
			case TBinop(OpAssign, left, right):
				inner(left, null);
				inner(right, left.t);
			case TBinop(OpAdd, left, right):
				inner(left, null);
				inner(right, null);
				// Haxe types `first([]) + "b"` as the `Null<String>` that `first` returns, but joined text is never null.
				var joined = GenericNeedAnalyzer.withoutNull(expression.t);
				if (joined != expression.t && TypeTools.follow(joined).match(TInst(_.toString() => "String", _)))
					expression.t = joined;
			case TFunction(fn):
				applyInFunction(fn.expr, fn.t);
			case TParenthesis(value) | TMeta(_, value):
				inner(value, expected);
				expression.t = value.t;
			case TCast(value, null):
				inner(value, expected ?? expression.t);
			case TBlock(_):
				// Here, because this walk already visits every body that the analysis and lowering read.
				ArrayPairLoop.rewrite(expression);
				var statements = switch (expression.expr) {
					case TBlock(current): current;
					case _: [];
				};
				for (index => statement in statements)
					inner(statement, index == statements.length - 1 ? expected : null);
				takeExpected(expression, expected);
			case TIf(condition, yes, no):
				inner(condition, null);
				inner(yes, expected);
				inner(no, expected);
				takeExpected(expression, expected);
			case TSwitch(subject, cases, otherwise):
				inner(subject, null);
				for (entry in cases) {
					for (value in entry.values)
						inner(value, null);
					inner(entry.expr, expected);
				}
				inner(otherwise, expected);
				takeExpected(expression, expected);
			case TTry(value, catches):
				inner(value, expected);
				for (entry in catches)
					inner(entry.expr, expected);
				takeExpected(expression, expected);
			case TObjectDecl(fields):
				var wanted = switch (TypeTools.follow(expected ?? expression.t)) {
					case TAnonymous(record): record.get().fields;
					case _: [];
				};
				for (field in fields) {
					var declared = Lambda.find(wanted, other -> other.name == field.name);
					inner(field.expr, declared == null ? null : declared.type);
					if (declared != null)
						takeNullElements(field.expr, declared.type);
				}
			case TArrayDecl(items):
				var element = GenericNeedAnalyzer.arrayElement(expected ?? expression.t);
				for (item in items)
					inner(item, element);
			case TCall(callee, arguments):
				if (expected != null)
					retypeCall(expression, callee, arguments, expected);
				inner(callee, null);
				given(arguments, callee.t);
			case TNew(classRef, _, arguments):
				if (expected != null)
					retypeNew(expression, expected);
				var parameters = switch (expression.expr) {
					case TNew(_, found, _): found;
					case _: [];
				};
				var constructor = classRef.get().constructor;
				if (constructor == null)
					given(arguments, expression.t);
				else
					given(arguments, TypeTools.applyTypeParameters(constructor.get().type, classRef.get().params, parameters));
			case _:
				TypedExprTools.iter(expression, value -> visit(value, null, result));
		}
	}

	/**
		`{l: ["k"]}` as a `{l:Array<Null<String>>}`: the new array holds nullable elements from the start.

		A record keeps the array as an untyped value, and a later read asks for the type that the record declares.
		Any other array gets a cast to that type. Lowering then converts a new array, as in `{l: names.copy()}`, and
		reports one that other code can still use.
	**/
	static function takeNullElements(value:TypedExpr, declared:Type):Void {
		var own = GenericNeedAnalyzer.arrayElement(value.t);
		var wanted = GenericNeedAnalyzer.arrayElement(declared);
		if (own == null || wanted == null || !loses(wanted, own) && !loses(own, wanted))
			return;
		if (!value.expr.match(TArrayDecl(_)))
			value.expr = TCast({expr: value.expr, t: value.t, pos: value.pos}, null);
		value.t = declared;
	}

	/** A branch may have given `expression` the type that was changed inside it. **/
	static function takeExpected(expression:TypedExpr, expected:Null<Type>):Void {
		if (expected != null && changedArguments(expression.t, expected) != null)
			expression.t = expected;
	}

	static function retypeNew(expression:TypedExpr, expected:Type):Void {
		switch (expression.expr) {
			case TNew(classRef, parameters, arguments):
				var changed = changedArguments(TInst(classRef, parameters), expected);
				var classType = classRef.get();
				if (changed == null || classType.isExtern || classType.constructor == null)
					return;
				for (index in 0...parameters.length)
					if (changed[index] != parameters[index]
						&& !isGivenDirectly(classType.constructor.get().type, classType.params[index], arguments.length))
						return;
				expression.expr = TNew(classRef, changed, arguments);
				expression.t = expected;
			case _:
		}
	}

	static function retypeCall(call:TypedExpr, callee:TypedExpr, arguments:Array<TypedExpr>, expected:Type):Void {
		var field = switch (callee.expr) {
			case TField(_, FStatic(_, _.get() => found)): found;
			case _: return;
		};
		if (field.params.length == 0 || changedArguments(call.t, expected) == null)
			return;
		var returned = switch [TypeTools.follow(field.type), TypeTools.follow(callee.t)] {
			case [TFun(_, declared), TFun(_, _)]: declared;
			case _: return;
		};
		var current:Array<Null<Type>> = [for (_ in field.params) null];
		var wanted:Array<Null<Type>> = [for (_ in field.params) null];
		match(field.type, callee.t, field.params, current);
		match(returned, expected, field.params, wanted);
		var changed = false;
		var next:Array<Type> = [];
		for (index => parameter in field.params) {
			var now = current[index];
			if (now == null)
				return;
			var other = wanted[index];
			if (other != null && losesInside(now, other)) {
				if (!isGivenDirectly(field.type, parameter, arguments.length))
					return;
				changed = true;
				next.push(other);
			} else
				next.push(now);
		}
		if (!changed)
			return;
		callee.t = TypeTools.applyTypeParameters(field.type, field.params, next);
		call.t = expected;
	}

	/** Whether every given argument that mentions `parameter` has exactly that type or `Null` of it. **/
	static function isGivenDirectly(signature:Type, parameter:TypeParameter, given:Int):Bool {
		return switch (TypeTools.follow(signature)) {
			case TFun(arguments, _):
				var direct = true;
				for (index in 0...arguments.length)
					if (index < given && !isParameter(GenericNeedAnalyzer.withoutNull(arguments[index].t), parameter)
						&& mentions(arguments[index].t, parameter))
						direct = false;
				direct;
			case _: false;
		};
	}

	static function isParameter(type:Type, parameter:TypeParameter):Bool {
		var own = GenericNeedAnalyzer.openParameter(parameter.t);
		var other = GenericNeedAnalyzer.openParameter(type);
		return own != null && other != null && GenericNeedAnalyzer.parameterId(own) == GenericNeedAnalyzer.parameterId(other);
	}

	static function mentions(type:Type, parameter:TypeParameter):Bool {
		if (isParameter(type, parameter))
			return true;
		return switch (TypeTools.follow(type)) {
			case TInst(_, inner) | TEnum(_, inner) | TAbstract(_, inner): Lambda.exists(inner, part -> mentions(part, parameter));
			case TFun(arguments, returned): mentions(returned, parameter) || Lambda.exists(arguments, argument -> mentions(argument.t, parameter));
			case TAnonymous(record): Lambda.exists(record.get().fields, field -> mentions(field.type, parameter));
			case _: false;
		};
	}

	/** Whether `from` is `Null<X>` and `to` is the same `X` without `Null`. **/
	static function loses(from:Type, to:Type):Bool {
		var inner = GenericNeedAnalyzer.withoutNull(from);
		return isNull(from) && !isNull(to) && TypeTools.toString(TypeTools.follow(inner)) == TypeTools.toString(TypeTools.follow(to));
	}

	/** `loses`, also for a type argument at any depth: `Cell<Null<Int>>` and `Cell<Int>` in `new Cell(Cell.of(n))`. **/
	static function losesInside(from:Type, to:Type):Bool
		return loses(from, to) || changedArguments(from, to) != null;

	static function isNull(type:Type):Bool
		return switch (type) {
			case TMono(ref): ref.get() != null && isNull(ref.get());
			case TLazy(force): isNull(force());
			case TType(_, _): isNull(TypeTools.follow(type, true));
			case TAbstract(_.get() => {pack: [], name: "Null"}, _): true;
			case _: false;
		};

	/**
		The type arguments of `actual` as `expected` wants them, or null when nothing changes. Both must be the same
		enum or class, no array, and differ only in arguments that lose their `Null`.
	**/
	static function changedArguments(actual:Type, expected:Type):Null<Array<Type>> {
		function change(given:Array<Type>, wanted:Array<Type>):Null<Array<Type>> {
			var changed = false;
			var next = [
				for (index => type in given)
					if (losesInside(type, wanted[index])) {
						changed = true;
						wanted[index];
					} else type
			];
			return changed ? next : null;
		}
		return switch [TypeTools.follow(actual), TypeTools.follow(expected)] {
			case [TEnum(actualRef, given), TEnum(expectedRef, wanted)]
				if (given.length == wanted.length && actualRef.toString() == expectedRef.toString()):
				change(given, wanted);
			case [TInst(actualRef, given), TInst(expectedRef, wanted)]
				if (given.length > 0 && RustStructPolicy.classKey(actualRef.get()) == RustStructPolicy.classKey(expectedRef.get())
					&& !(actualRef.get().pack.length == 0 && actualRef.get().name == "Array")):
				change(given, wanted);
			case _: null;
		};
	}

	/** Records what `used` gives for each of `parameters` where `declared` names it. **/
	static function match(declared:Type, used:Type, parameters:Array<TypeParameter>, found:Array<Null<Type>>):Void {
		for (index => parameter in parameters)
			if (isParameter(declared, parameter)) {
				if (found[index] == null || !isNull(found[index]))
					found[index] = used;
				return;
			}
		switch [TypeTools.follow(declared), TypeTools.follow(used)] {
			case [TInst(_, left), TInst(_, right)] | [TEnum(_, left), TEnum(_, right)] | [TAbstract(_, left), TAbstract(_, right)]
				if (left.length == right.length):
				for (index in 0...left.length)
					match(left[index], right[index], parameters, found);
			case [TFun(left, leftResult), TFun(right, rightResult)] if (left.length == right.length):
				for (index in 0...left.length)
					match(left[index].t, right[index].t, parameters, found);
				match(leftResult, rightResult, parameters, found);
			case _:
		}
	}
}
#end
