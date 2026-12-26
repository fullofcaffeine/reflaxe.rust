package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	Finds the library classes whose text a program can ask for through untyped code.

	Why
	- `Sys.println(map)` passes the map as an untyped value and asks for its text at run time. Haxe's dead-code
	  elimination sees no call of `toString` there and removes the method, so the program printed the class
	  name. Keeping every library `toString` instead would demand text from the values of maps that nobody
	  prints.

	What
	- `visit` looks at one typed expression of the application and records the library classes inside every
	  value that becomes untyped, becomes text, or is given to a method's own type parameter.

	How
	- Runs before elimination, on the tree walk that `SupportCrateRequestPlanner` makes anyway. The compiler
	  then keeps `toString` of the recorded classes (`RustCompiler.keepPrintedText`).
	- A value given to the type parameter of a class, as in `new Box(map)`, is not followed into the class.
**/
class PrintedStdTypes {
	/** The keys (`ClassType` pack and name) of the recorded classes. **/
	public final classes:Map<String, Bool> = [];

	/** The enum types whose arguments were recorded. **/
	final enums:Map<String, Bool> = [];

	public function new() {}

	public function visit(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TCall(callee, arguments):
				var declared = switch (callee.expr) {
					case TField(object, FInstance(_, _, fieldRef)):
						if (fieldRef.get().name == "toString" || fieldRef.get().name == "join")
							add(object.t);
						fieldRef.get();
					case TField(_, FStatic(_, fieldRef)): fieldRef.get();
					case _: null;
				};
				addArguments(declared == null ? callee.t : declared.type, declared == null ? [] : declared.params, arguments);
			case TNew(classRef, _, arguments) if (classRef.get().constructor != null):
				addArguments(classRef.get().constructor.get().type, [], arguments);
			case TVar(variable, value) if (value != null && isUntyped(variable.t)):
				add(value.t);
			case TBinop(OpAssign, target, value) if (isUntyped(target.t)):
				add(value.t);
			case TBinop(OpAdd | OpAssignOp(OpAdd), left, right) if (isString(expression.t)):
				add(left.t);
				add(right.t);
			case TCast(value, _) if (isUntyped(expression.t)):
				add(value.t);
			case TArrayDecl(values):
				switch (TypeTools.follow(expression.t)) {
					case TInst(_, [element]) if (isUntyped(element)):
						for (value in values)
							add(value.t);
					case _:
				}
			case TObjectDecl(fields):
				switch (TypeTools.follow(expression.t)) {
					case TAnonymous(anonymous):
						for (declared in anonymous.get().fields)
							if (isUntyped(declared.type))
								for (field in fields)
									if (field.name == declared.name)
										add(field.expr.t);
					case _:
				}
			case TFunction(fn) if (isUntyped(fn.t)):
				addReturns(fn.expr);
			case _:
		}
	}

	function addReturns(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TReturn(value) if (value != null):
				add(value.t);
			case TFunction(_):
			case _:
				TypedExprTools.iter(expression, addReturns);
		}
	}

	function addArguments(type:Type, parameters:Array<TypeParameter>, arguments:Array<TypedExpr>):Void {
		switch (TypeTools.follow(type)) {
			case TFun(declared, _):
				for (index in 0...arguments.length)
					if (index < declared.length && (isUntyped(declared[index].t) || isParameter(declared[index].t, parameters)))
						add(arguments[index].t);
			case _:
		}
	}

	static function isParameter(type:Type, parameters:Array<TypeParameter>):Bool {
		return parameters.length > 0 && switch (TypeTools.follow(type)) {
			case TInst(classRef, _): classRef.get().kind.match(KTypeParameter(_))
				&& Lambda.exists(parameters, parameter -> parameter.name == classRef.get().name);
			case _: false;
		}
	}

	static function isUntyped(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TDynamic(_): true;
			case TAbstract(abstractRef, [inner]) if (abstractRef.get().name == "Null" && abstractRef.get().pack.length == 0): isUntyped(inner);
			case TAbstract(abstractRef, _): abstractRef.get().name == "Any" && abstractRef.get().pack.length == 0;
			case _: false;
		}
	}

	/** Whether `type` is Haxe's `String` or `Null<String>`, also through a typedef. **/
	public static function isString(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): classRef.get().name == "String" && classRef.get().pack.length == 0;
			case _: false;
		}
	}

	/** Records the library classes in the text of a value of `type`. A record can contain itself, so the depth is limited. **/
	function add(type:Null<Type>, depth:Int = 0):Void {
		if (type == null || depth > 6)
			return;
		switch (TypeTools.follow(type)) {
			case TInst(classRef, parameters):
				var classType = classRef.get();
				if (classType.kind.match(KTypeParameter(_)))
					return;
				if (!classType.isExtern && hasText(classType))
					classes.set(key(classType), true);
				for (parameter in parameters)
					add(parameter, depth + 1);
			case TEnum(enumRef, parameters):
				// The text of an enum value has the text of its arguments.
				var name = TypeTools.toString(TypeTools.follow(type));
				if (enums.exists(name))
					return;
				enums.set(name, true);
				for (constructor in enumRef.get().constructs)
					switch (TypeTools.follow(TypeTools.applyTypeParameters(constructor.type, enumRef.get().params, parameters))) {
						case TFun(arguments, _):
							for (argument in arguments)
								add(argument.t, depth + 1);
						case _:
					}
				for (parameter in parameters)
					add(parameter, depth + 1);
			case TAnonymous(anonymous):
				for (field in anonymous.get().fields)
					add(field.type, depth + 1);
			case TAbstract(abstractRef, parameters):
				if (!abstractRef.get().meta.has(":coreType"))
					add(Context.followWithAbstracts(type, true), depth + 1);
				for (parameter in parameters)
					add(parameter, depth + 1);
			case _:
		}
	}

	static function hasText(classType:ClassType):Bool
		return Lambda.exists(classType.fields.get(), field -> field.name == "toString");

	public static function key(classType:ClassType):String
		return classType.pack.concat([classType.name]).join(".");
}
#end
