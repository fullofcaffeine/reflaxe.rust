package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/** Which diagnostic family a rejected `@:rustStruct` declaration or use belongs to. **/
enum RustStructViolationKind {
	/** The struct declaration itself (`HXRS-RUST-STRUCT-SHAPE`). **/
	StructShape;

	/** A use of a struct value (`HXRS-RUST-STRUCT-USE`). **/
	StructUse;

	/** `@:rustStruct` written somewhere other than a class (`HXRS-METADATA-PLACEMENT`). **/
	StructPlacement;

	/** `@:rustDerive` with more than one parameter (`HXRS-METADATA-ARITY`). **/
	StructDeriveArity;
}

/** The result of validating a program: whether it declares any struct, and the first violation. **/
typedef RustStructValidation = {
	var hasStructs:Bool;
	var violation:Null<RustStructViolation>;
}

/** One rejected `@:rustStruct` declaration or use, at its exact Haxe source position. **/
typedef RustStructViolation = {
	var kind:RustStructViolationKind;
	var message:String;
	var pos:Position;
}

/**
	RustStructValidator

	Why
	- A `@:rustStruct` class lowers to a plain Rust `Copy` struct, so each use copies the value. Haxe
	  class values are references: they have identity (`==` compares references), can be `null`, and can
	  be stored as `Dynamic` and inspected by reflection. Copying is indistinguishable from sharing only
	  when none of those operations can reach a struct value.
	- Lowering cannot see every such path (many are implicit in the typed AST), so these rules run once
	  over the complete typed program before lowering and reject each one at its source position. The
	  representation analyzer independently rejects every real Dynamic crossing of a struct value, so a
	  flow this walk misses still fails at its source position.

	What
	- Declaration rules: a final class with only final Int/Float/Bool/struct fields (computed
	  `(get, never)` properties allowed), no supertypes or type parameters, a straight-line constructor
	  that assigns every field once, supported metadata, and consistent `@:rustDerive` traits.
	- Use rules: no `==`/`!=` (metal allows it with `@:rustDerive("PartialEq")`), no Array identity
	  search, no `null`, no flow between a struct and Dynamic/Any/anonymous/generic types, no reflection
	  or type tests, no `throw`/`catch`, no field writes after construction, no captured-and-reassigned
	  locals or parameters, string conversion only through the struct's own `toString():String`, and
	  struct fields of ordinary classes assigned before any other use of `this`.
	- Metal mutable structs (haxe_rust-pfb4): a field write or mutating call must change `this`, a local,
	  or an element of an owned local `Vec` (`checkWritablePlace`); parameters, loop variables, shared
	  arrays, class-instance and static fields, temporaries, captured locals, references to mutating
	  methods, and `inline` mutating methods are rejected, and `@:rustMutating` must match the inference.

	How
	- `validate` checks declarations, then every signature, then every body, and returns the first
	  violation (or null). It does nothing unless some class opts in, so programs without structs pay one
	  metadata scan.
**/
class RustStructValidator {
	static final allowedDerives = ["Clone", "Copy", "Debug", "PartialEq", "PartialOrd", "Eq", "Ord", "Hash"];
	static final comparisonDerives = ["PartialEq", "PartialOrd", "Eq", "Ord", "Hash"];
	static final floatIncompatibleDerives = ["Eq", "Ord", "Hash"];
	static final derivePrerequisites = ["PartialOrd" => ["PartialEq"], "Eq" => ["PartialEq"], "Ord" => ["PartialOrd", "Eq"]];
	static final arrayIdentityMethods = ["indexOf", "lastIndexOf", "contains", "remove"];
	static final unsupportedClassMeta = [":rustImpl", ":native", ":rustNativeWrapper"];
	static final unsupportedMethodMeta = [":async", ":rustAsync"];
	static final mutatingMeta = [":rustMutating", "rustMutating"];

	final metal:Bool;
	final reportAt:Position->Bool;
	final mutation = new RustStructMutation();
	var violation:Null<RustStructViolation> = null;

	/** Locals that are function parameters or `for` loop variables, seen so far in the walk. **/
	final parameterIds:Map<Int, Bool> = [];
	final loopVariableIds:Map<Int, Bool> = [];

	/** Local arrays of the function being checked that stay a plain `Vec` (`LocalArrayOwnershipAnalyzer`). **/
	var ownedArrayIds:Map<Int, Bool> = [];

	/** The body of the member function being checked, for rules that need the whole function. **/
	var currentFunctionBody:Null<TypedExpr> = null;

	function new(metal:Bool, reportAt:Position->Bool) {
		this.metal = metal;
		this.reportAt = reportAt;
	}

	public static function validate(moduleTypes:Array<ModuleType>, metal:Bool, reportAt:Position->Bool):RustStructValidation {
		var classes:Array<ClassType> = [];
		var enums:Array<EnumType> = [];
		var misplaced:Null<Position> = null;
		var anyStruct = false;
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(classRef):
					var classType = classRef.get();
					if (classType == null)
						continue;
					if (RustStructPolicy.isRustStruct(classType))
						anyStruct = true;
					for (field in classType.fields.get().concat(classType.statics.get()))
						if (misplaced == null && field.meta.has(RustStructPolicy.META))
							misplaced = field.meta.extract(RustStructPolicy.META)[0].pos;
					classes.push(classType);
				case TEnumDecl(enumRef):
					var enumType = enumRef.get();
					if (enumType == null)
						continue;
					if (misplaced == null && enumType.meta.has(RustStructPolicy.META))
						misplaced = enumType.meta.extract(RustStructPolicy.META)[0].pos;
					enums.push(enumType);
				case TTypeDecl(typedefRef):
					var typedefType = typedefRef.get();
					if (misplaced == null && typedefType != null && typedefType.meta.has(RustStructPolicy.META))
						misplaced = typedefType.meta.extract(RustStructPolicy.META)[0].pos;
				case TAbstract(abstractRef):
					var abstractType = abstractRef.get();
					if (misplaced == null && abstractType != null && abstractType.meta.has(RustStructPolicy.META))
						misplaced = abstractType.meta.extract(RustStructPolicy.META)[0].pos;
			}
		}
		if (misplaced != null)
			return {hasStructs: anyStruct, violation: {kind: StructPlacement, message: '`@:rustStruct` applies only to a `final class`', pos: misplaced}};
		if (!anyStruct)
			return {hasStructs: false, violation: null};
		var validator = new RustStructValidator(metal, reportAt);
		for (classType in classes)
			if (RustStructPolicy.isRustStruct(classType) && validator.violation == null)
				validator.checkDeclaration(classType);
		for (enumType in enums)
			if (validator.violation == null)
				validator.checkEnum(enumType);
		var userClasses = [for (classType in classes) if (reportAt(classType.pos)) classType];
		for (classType in userClasses)
			if (validator.violation == null)
				validator.checkClassSignatures(classType);
		for (classType in userClasses)
			if (validator.violation == null)
				validator.checkClassBodies(classType);
		return {hasStructs: true, violation: validator.violation};
	}

	// ---------------------------------------------------------------------------------------------
	// Declarations

	function checkDeclaration(classType:ClassType):Void {
		var name = classType.name;
		var meta = classType.meta.extract(RustStructPolicy.META);
		if (meta.length > 0 && meta[0].params != null && meta[0].params.length > 0)
			return shape('`@:rustStruct` takes no parameters', meta[0].pos);
		if (classType.isInterface || classType.isExtern)
			return shape('`@:rustStruct` applies only to an ordinary Haxe class, not an interface or extern', classType.pos);
		if (!classType.isFinal)
			return shape('`@:rustStruct` class `$name` must be declared `final class`: a subclass could add identity or mutation',
				classType.pos);
		if (classType.superClass != null)
			return shape('`@:rustStruct` class `$name` cannot extend another class', classType.pos);
		if (classType.interfaces.length > 0)
			return shape('`@:rustStruct` class `$name` cannot implement interfaces in this version', classType.pos);
		if (classType.params.length > 0)
			return shape('`@:rustStruct` class `$name` cannot have type parameters in this version', classType.pos);
		for (entry in classType.meta.get())
			if (unsupportedClassMeta.indexOf(entry.name) >= 0)
				return shape('`@${entry.name}` is not supported on a `@:rustStruct` class in this version', entry.pos);

		for (field in classType.fields.get()) {
			switch (field.kind) {
				case FVar(read, write):
					if (isComputedProperty(field, read, write)) {
						var computedError = typeError(field.type, false, []);
						if (computedError != null)
							return shape('property `${field.name}` $computedError', field.pos);
						continue;
					}
					if (!field.isFinal && !metal)
						return shape('field `${field.name}` of `@:rustStruct` class `$name` is mutable: a mutable struct field follows Rust value semantics (each copy changes on its own), so it needs the metal profile',
							field.pos);
					var plainField = read.match(AccNormal) && (field.isFinal ? write.match(AccCtor) : write.match(AccNormal));
					if (!plainField)
						return shape(metal ? 'field `${field.name}` of `@:rustStruct` class `$name` must be a plain `final` or `var` field (or a `(get, never)` property)' : 'field `${field.name}` of `@:rustStruct` class `$name` must be a plain `final` field (or a `(get, never)` property): struct values are immutable',
							field.pos);
					var fieldError = structFieldTypeError(field.type, [classTypeKey(classType) => true]);
					if (fieldError != null)
						return shape('field `${field.name}` of `@:rustStruct` class `$name` $fieldError', field.pos);
				case FMethod(kind):
					if (kind.match(MethDynamic))
						return shape('`@:rustStruct` class `$name` cannot have dynamic methods', field.pos);
					for (entry in field.meta.get())
						if (unsupportedMethodMeta.indexOf(entry.name) >= 0 || !metal && mutatingMeta.indexOf(entry.name) >= 0)
							return shape('`@${entry.name}` is not supported on a `@:rustStruct` method in this version', entry.pos);
					if (metal) {
						var mutating = mutation.isMutating(classType, field.name);
						for (entry in field.meta.get())
							if (mutatingMeta.indexOf(entry.name) >= 0 && !mutating)
								return shape('method `${field.name}` of `@:rustStruct` class `$name` is marked `@${entry.name}` but never changes a field of `this`',
									entry.pos);
						if (mutating && kind.match(MethInline))
							return shape('mutating method `${field.name}` of `@:rustStruct` class `$name` cannot be `inline`: Haxe would inline it on a copy of the receiver, so the change would be lost',
								field.pos);
						if (mutating && field.name == "toString")
							return shape('method `toString` of `@:rustStruct` class `$name` cannot change a field: string conversion works on a copy',
								field.pos);
					}
			}
		}
		checkDerives(classType);
		if (violation == null && classType.constructor != null)
			checkConstructorShape(classType, classType.constructor.get());
	}

	/**
		Checks `@:rustDerive` with the emitter's grammar (one parameter: a path string or an array of path
		strings) and Rust's derive prerequisites, so a bad derive fails here rather than in rustc.
	**/
	function checkDerives(classType:ClassType):Void {
		var name = classType.name;
		var entries = classType.meta.extract(":rustDerive");
		var derived = deriveNames(classType);
		for (entry in entries)
			if (entry.params != null && entry.params.length > 1)
				return violate(StructDeriveArity, '`@:rustDerive` takes one parameter: a trait name or an array of trait names', entry.pos);
		var pos = entries.length > 0 ? entries[0].pos : classType.pos;
		var hasFloat = Lambda.exists(storedFields(classType), field -> containsFloat(field.type));
		for (derive in derived) {
			if (allowedDerives.indexOf(derive) < 0)
				return shape('`@:rustDerive("$derive")` is not supported on a `@:rustStruct` class; allowed: ${allowedDerives.join(", ")}', pos);
			if (hasFloat && floatIncompatibleDerives.indexOf(derive) >= 0)
				return shape('`@:rustDerive("$derive")` is impossible for `$name`: a Float field cannot implement `$derive`', pos);
			var prerequisites = derivePrerequisites.get(derive);
			if (prerequisites != null)
				for (prerequisite in prerequisites)
					if (derived.indexOf(prerequisite) < 0)
						return shape('`@:rustDerive("$derive")` on `$name` also needs `$prerequisite`', pos);
			if (comparisonDerives.indexOf(derive) >= 0)
				for (field in storedFields(classType)) {
					var nested = structClass(field.type);
					if (nested != null && deriveNames(nested).indexOf(derive) < 0)
						return shape('`@:rustDerive("$derive")` on `$name` needs the same derive on `${nested.name}` (field `${field.name}`)', pos);
				}
		}
	}

	function checkConstructorShape(classType:ClassType, ctor:ClassField):Void {
		var ctorExpr = ctor.expr();
		var body = functionBody(ctorExpr);
		if (body == null)
			return;
		var statements = switch (body.expr) {
			case TBlock(exprs): exprs;
			case _: [body];
		};
		var assigned:Map<String, Bool> = [];
		for (statement in statements) {
			var assignment = thisFieldAssignment(statement);
			if (assignment != null) {
				if (assigned.exists(assignment.field))
					return shape('the `@:rustStruct` constructor assigns field `${assignment.field}` more than once', statement.pos);
				assigned.set(assignment.field, true);
				if (mentionsThis(assignment.value))
					return shape('a `@:rustStruct` constructor cannot read `this` before the value exists', assignment.value.pos);
				if (containsReturn(assignment.value))
					return shape('a `@:rustStruct` constructor cannot return early', assignment.value.pos);
			} else {
				if (mentionsThis(statement))
					return shape('a `@:rustStruct` constructor may use `this` only as `this.field = value;` statements', statement.pos);
				if (containsReturn(statement))
					return shape('a `@:rustStruct` constructor cannot return early', statement.pos);
			}
		}
		for (field in storedFields(classType))
			if (!assigned.exists(field.name))
				return shape('the `@:rustStruct` constructor must assign field `${field.name}`', ctor.pos);
	}

	/** Haxe enums lower to Rust enums deriving Clone and PartialEq; a struct payload is not supported yet. **/
	function checkEnum(enumType:EnumType):Void {
		for (name in enumType.names) {
			var construct = enumType.constructs.get(name);
			switch (TypeTools.follow(construct.type)) {
				case TFun(args, _):
					for (arg in args)
						if (RustStructPolicy.mentionsStructValue(arg.t))
							return use('enum constructor `${enumType.name}.$name` cannot carry a `@:rustStruct` value in this version',
								construct.pos);
				case _:
			}
		}
	}

	// ---------------------------------------------------------------------------------------------
	// Signatures (checked for every class before any body, so errors point at declarations)

	function checkClassSignatures(classType:ClassType):Void {
		var members = [for (field in classType.fields.get()) {field: field, isStatic: false}]
			.concat([for (field in classType.statics.get()) {field: field, isStatic: true}]);
		if (classType.constructor != null)
			members.push({field: classType.constructor.get(), isStatic: false});
		for (member in members) {
			var field = member.field;
			switch (field.kind) {
				case FVar(_, _):
					var fieldError = typeError(field.type, false, []);
					if (fieldError != null)
						return use('field `${field.name}` $fieldError', field.pos);
				case FMethod(_):
					switch (TypeTools.follow(field.type)) {
						case TFun(args, ret):
							for (arg in args) {
								var argError = typeError(arg.t, false, []);
								if (argError != null)
									return use('parameter `${arg.name}` of `${field.name}` $argError', field.pos);
							}
							var returnError = typeError(ret, false, []);
							if (returnError != null)
								return use('the return type of `${field.name}` $returnError', field.pos);
						case _:
					}
			}
		}
		if (!RustStructPolicy.isRustStruct(classType))
			checkOwnerFields(classType);
	}

	/**
		A struct-typed field of an ordinary class has no null value, so it must hold a value before the
		object can be observed: either a declaration initializer, or a top-level `this.field = value;`
		constructor statement that comes before any other statement using `this`.
	**/
	function checkOwnerFields(classType:ClassType):Void {
		var structFields = [for (field in storedFields(classType)) if (RustStructPolicy.isRustStructType(field.type)) field];
		for (member in classType.statics.get())
			if (member.kind.match(FVar(_, _)) && RustStructPolicy.isRustStructType(member.type) && member.expr() == null)
				return use('static field `${member.name}` of a `@:rustStruct` type needs an initializer: it would otherwise be null', member.pos);
		if (structFields.length == 0)
			return;
		if (classType.superClass != null)
			return use('class `${classType.name}` cannot store a `@:rustStruct` field while it extends another class in this version: the base constructor could observe the field before it is assigned',
				structFields[0].pos);
		if (classType.constructor == null)
			return use('field `${structFields[0].name}` holds a `@:rustStruct` value, so `${classType.name}` needs a constructor that assigns it (a struct has no null value)',
				structFields[0].pos);
		var body = functionBody(classType.constructor.get().expr());
		var statements = body == null ? [] : switch (body.expr) {
			case TBlock(exprs): exprs;
			case _: [body];
		};
		var assigned:Map<String, Bool> = [];
		for (statement in statements) {
			var assignment = thisFieldAssignment(statement);
			if (assignment != null && !mentionsThis(assignment.value)) {
				assigned.set(assignment.field, true);
				continue;
			}
			if (mentionsThis(statement))
				break;
			if (containsReturn(statement))
				return use('`${classType.name}`\'s constructor can return before it assigns its `@:rustStruct` field(s); assign them before any early return (a struct has no null value)',
					statement.pos);
		}
		for (field in structFields)
			if (!assigned.exists(field.name))
				return use('field `${field.name}` holds a `@:rustStruct` value, so `${classType.name}`\'s constructor must assign it before any other use of `this` (a struct has no null value)',
					field.pos);
	}

	// ---------------------------------------------------------------------------------------------
	// Bodies

	function checkClassBodies(classType:ClassType):Void {
		var members = classType.fields.get().concat(classType.statics.get());
		if (classType.constructor != null) {
			if (RustStructPolicy.isRustStruct(classType))
				checkStructConstructorBody(classType.constructor.get());
			else
				members.push(classType.constructor.get());
		}
		for (field in members) {
			var expr = field.expr();
			if (expr == null)
				continue;
			switch (field.kind) {
				case FVar(_, _):
					checkFlow(expr, field.type);
					checkUses(expr, field.type);
				case FMethod(_):
					if (metal && RustStructPolicy.isRustStruct(classType) && mutation.isMutating(classType, field.name)) {
						var closureRead = closureReadingThis(expr);
						if (closureRead != null)
							return use('a closure in mutating method `${field.name}` of a `@:rustStruct` value cannot read `this`: it holds a copy that later changes do not reach; copy the fields it needs into locals first',
								closureRead);
					}
					checkFunction(expr);
			}
			if (violation != null)
				return;
		}
	}

	/**
		The position of the first read in `body` (a `catch` block) of a struct local declared outside it
		that the current function changes anywhere (reassignment, field write, or mutating call). Lowering
		would have to share that local with the `catch` through a runtime cell, which a struct does not have.
	**/
	function changedStructLocalRead(body:TypedExpr):Null<Position> {
		if (currentFunctionBody == null)
			return null;
		var changed:Map<Int, Bool> = [];
		function markRoot(target:TypedExpr):Void {
			switch (RustStructMutation.placeRoot(target).expr) {
				case TLocal(v) if (RustStructPolicy.isRustStructType(v.t)):
					changed.set(v.id, true);
				case _:
			}
		}
		function scanChanges(e:TypedExpr):Void {
			switch (e.expr) {
				case TBinop(OpAssign | OpAssignOp(_), target, _):
					if (isStructFieldAccess(target) || unwrap(target).expr.match(TLocal(_)))
						markRoot(target);
				case TUnop(OpIncrement | OpDecrement, _, target) if (isStructFieldAccess(target)):
					markRoot(target);
				case TCall(callee, _):
					switch (unwrap(callee).expr) {
						case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
							markRoot(receiver);
						case _:
					}
				case TBlock(statements):
					for (statement in RustStructMutation.withoutFieldHolders(statements))
						scanChanges(statement);
					return;
				case _:
			}
			TypedExprTools.iter(e, scanChanges);
		}
		scanChanges(currentFunctionBody);
		var declaredInside:Map<Int, Bool> = [];
		var found:Null<Position> = null;
		function scanReads(e:TypedExpr):Void {
			if (found != null)
				return;
			switch (e.expr) {
				case TVar(v, _):
					declaredInside.set(v.id, true);
				case TLocal(v) if (changed.exists(v.id) && !declaredInside.exists(v.id)):
					found = e.pos;
					return;
				case _:
			}
			TypedExprTools.iter(e, scanReads);
		}
		scanReads(body);
		return found;
	}

	/**
		The position of the first write in `body` (a `catch` block) that changes a struct local declared
		outside it: a reassignment, a field write, or a mutating method call. Lowering would have to share
		that local through a runtime cell, which a struct does not have.
	**/
	function outerStructLocalChange(body:TypedExpr):Null<Position> {
		var declaredInside:Map<Int, Bool> = [];
		var found:Null<Position> = null;
		function changes(target:TypedExpr, pos:Position):Void {
			if (found != null)
				return;
			switch (RustStructMutation.placeRoot(target).expr) {
				case TLocal(v) if (RustStructPolicy.isRustStructType(v.t) && !declaredInside.exists(v.id)):
					found = pos;
				case _:
			}
		}
		function scan(e:TypedExpr):Void {
			if (found != null)
				return;
			switch (e.expr) {
				case TVar(v, _):
					declaredInside.set(v.id, true);
				case TBinop(OpAssign | OpAssignOp(_), target, _):
					if (isStructFieldAccess(target) || RustStructPolicy.isRustStructType(unwrap(target).t) && unwrap(target).expr.match(TLocal(_)))
						changes(target, e.pos);
				case TUnop(OpIncrement | OpDecrement, _, target) if (isStructFieldAccess(target)):
					changes(target, e.pos);
				case TCall(callee, _):
					switch (unwrap(callee).expr) {
						case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
							changes(receiver, e.pos);
						case _:
					}
				case TBlock(statements):
					for (statement in RustStructMutation.withoutFieldHolders(statements))
						scan(statement);
					return;
				case _:
			}
			TypedExprTools.iter(e, scan);
		}
		scan(body);
		return found;
	}

	/**
		The position of the first nested function in `body` that reads `this` (directly or through the
		`var _gthis = this` alias Haxe introduces for closures), or null.
	**/
	static function closureReadingThis(body:TypedExpr):Null<Position> {
		var thisAliases:Map<Int, Bool> = [];
		var found:Null<Position> = null;
		function scan(e:TypedExpr, insideClosure:Bool):Void {
			if (found != null)
				return;
			switch (e.expr) {
				case TVar(v, init) if (init != null && unwrap(init).expr.match(TConst(TThis))):
					thisAliases.set(v.id, true);
				case TConst(TThis) if (insideClosure):
					found = e.pos;
					return;
				case TLocal(v) if (insideClosure && thisAliases.exists(v.id)):
					found = e.pos;
					return;
				case TFunction(fn) if (!insideClosure):
					scan(fn.expr, true);
					return;
				case _:
			}
			TypedExprTools.iter(e, child -> scan(child, insideClosure));
		}
		switch (body.expr) {
			case TFunction(fn): scan(fn.expr, false);
			case _: scan(body, false);
		}
		return found;
	}

	/**
		A struct constructor's top-level `this.field = value;` statements initialize the value (the shape
		check already proved each runs once and reads no `this`), so only their values are checked; every
		other statement is checked like any body.
	**/
	function checkStructConstructorBody(ctor:ClassField):Void {
		var ctorExpr = ctor.expr();
		if (ctorExpr == null)
			return;
		switch (ctorExpr.expr) {
			case TFunction(fn):
				enterFunction(fn);
				checkCapturedReassignments(fn.expr, [for (arg in fn.args) arg.v]);
				var statements = switch (fn.expr.expr) {
					case TBlock(exprs): exprs;
					case _: [fn.expr];
				};
				for (statement in statements) {
					if (violation != null)
						return;
					var assignment = thisFieldAssignment(statement);
					checkUses(assignment != null ? assignment.value : statement, null);
				}
			case _:
		}
	}

	function checkFunction(expr:TypedExpr):Void {
		switch (expr.expr) {
			case TFunction(fn):
				enterFunction(fn);
				checkCapturedReassignments(fn.expr, [for (arg in fn.args) arg.v]);
				if (violation == null)
					checkUses(fn.expr, fn.t);
			case _:
				ownedArrayIds = LocalArrayOwnershipAnalyzer.analyze(expr, mutation).owned;
				checkUses(expr, null);
		}
	}

	/** Records `fn`'s parameters and the local arrays of its body that stay a plain `Vec`. **/
	function enterFunction(fn:TFunc):Void {
		currentFunctionBody = fn.expr;
		for (arg in fn.args)
			parameterIds.set(arg.v.id, true);
		if (metal && fn.expr != null)
			ownedArrayIds = LocalArrayOwnershipAnalyzer.analyze(fn.expr, mutation).owned;
	}

	/** Walks one expression; `returnType` is the enclosing function's return type for `return` checks. **/
	function checkUses(root:TypedExpr, returnType:Null<Type>):Void {
		function visit(e:TypedExpr, returnType:Null<Type>, statement:Bool):Void {
			// `statement` means the value of `e` is discarded (a block statement, a loop body, a branch of a
			// discarded `if`/`switch`, or a Void function body).
			if (violation != null || e == null)
				return;
			// A discarded result (`points.pop();`, or a block or branch whose last expression is one) is
			// never stored or read, so its nullable type is harmless.
			var discarded = statement;
			// A method reference (`points.pop` as a callee) is not a stored value: its call result is
			// checked at the call, its signature with the declaration, and a stored bound method as a local.
			var methodReference = e.expr.match(TField(_, _)) && TypeTools.follow(e.t).match(TFun(_, _));
			var expressionError = discarded || methodReference ? null : typeError(e.t, false, []);
			if (expressionError != null && !isNullConstant(e))
				return use('this expression $expressionError', e.pos);
			switch (e.expr) {
				case TConst(TNull) if (structClass(e.t) != null):
					return use('a `@:rustStruct` value cannot be null', e.pos);
				case TBinop(OpEq | OpNotEq, left, right) if (structClass(left.t) != null || structClass(right.t) != null):
					if (!metal)
						return use('`==` and `!=` compare Haxe class instances by identity, which a `@:rustStruct` value does not have; compare its fields instead',
							e.pos);
					var structType = structClass(structClass(left.t) != null ? left.t : right.t);
					if (deriveNames(structType).indexOf("PartialEq") < 0)
						return use('`==` on a `@:rustStruct` value needs `@:rustDerive("PartialEq")` (metal compares struct values field by field)',
							e.pos);
				case TBinop(OpAssign | OpAssignOp(_), lhs, rhs):
					if (isStructFieldAccess(lhs)) {
						if (!metal)
							return use('a `@:rustStruct` field cannot be assigned after construction: struct values are immutable', e.pos);
						checkWritablePlace(lhs, e.pos);
						if (violation == null && e.expr.match(TBinop(OpAssignOp(_), _, _)))
							checkRepeatablePlace(lhs, e.pos);
						if (violation != null)
							return;
					}
					checkFlow(rhs, lhs.t);
				case TUnop(OpIncrement | OpDecrement, _, target) if (isStructFieldAccess(target)):
					if (!metal)
						return use('a `@:rustStruct` field cannot be modified after construction: struct values are immutable', e.pos);
					checkWritablePlace(target, e.pos);
					if (violation == null)
						checkRepeatablePlace(target, e.pos);
					if (violation != null)
						return;
				case TField(_, FClosure(owner, fieldRef)) if (owner != null && mutation.isMutating(owner.c.get(), fieldRef.get().name)):
					return use('mutating method `${fieldRef.get().name}` of a `@:rustStruct` value cannot be used as a function value: calling it later would change a copy',
						e.pos);
				case TBinop(OpAdd, left, right) if (isStringType(e.t)):
					for (operand in [left, right])
						if (RustStructPolicy.isRustStructType(operand.t) && !hasToString(operand.t))
							return use('converting a `@:rustStruct` value to String needs a `toString():String` method on the struct', operand.pos);
				case TVar(v, init):
					var localError = typeError(v.t, false, []);
					if (localError != null)
						return use('local `${v.name}` $localError', e.pos);
					if (init != null)
						checkFlow(init, v.t);
					if (init != null && metal && isGeneratedLoopElement(v, init))
						loopVariableIds.set(v.id, true);
				case TReturn(value) if (value != null && returnType != null):
					checkFlow(value, returnType);
				case TThrow(value) if (RustStructPolicy.mentionsStructValue(value.t)):
					return use('a `@:rustStruct` value cannot be thrown: exceptions are stored as Dynamic', e.pos); // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
				case TTry(_, catches):
					for (c in catches)
						if (RustStructPolicy.mentionsStructValue(c.v.t))
							return use('a `@:rustStruct` type cannot be caught: catching tests the runtime type of a Dynamic value', e.pos); // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
					for (c in catches) {
						var changedInCatch = outerStructLocalChange(c.expr);
						if (changedInCatch != null)
							return use('a `@:rustStruct` local declared outside a `catch` block cannot be changed inside it in this version; store the new value after the `try` statement instead',
								changedInCatch);
						var readInCatch = changedStructLocalRead(c.expr);
						if (readInCatch != null)
							return use('a `@:rustStruct` local that this function changes cannot be read inside a `catch` block in this version; copy the value into a local before the `try` statement',
								readInCatch);
					}
				case TCast(value, _) if (isAbstractOverStruct(e.t) || isAbstractOverStruct(value.t)):
					return use('an abstract over a `@:rustStruct` class is not supported in this version', e.pos);
				case TCast(value, _) if (RustStructPolicy.mentionsStructValue(value.t) || RustStructPolicy.mentionsStructValue(e.t)):
					return use('a `@:rustStruct` value cannot be cast', e.pos);
				case TTypeExpr(TClassDecl(classRef)) if (RustStructPolicy.isRustStruct(classRef.get())):
					return use('a `@:rustStruct` class cannot be used as a runtime value (reflection and type tests need class identity)',
						e.pos);
				case TObjectDecl(fields):
					for (field in fields)
						if (RustStructPolicy.mentionsStructValue(field.expr.t))
							return use('an anonymous structure cannot hold a `@:rustStruct` value in this version', field.expr.pos);
				case TArrayDecl(values):
					var element = arrayElementType(e.t);
					if (element != null)
						for (value in values)
							checkFlow(value, element);
				case TNew(classRef, params, args):
					var created = classRef.get();
					if (created.constructor != null) {
						var ctorType = TypeTools.applyTypeParameters(created.constructor.get().type, created.params, params);
						checkArgumentFlowForType(ctorType, args);
					}
				case TCall(callee, args):
					checkCall(e, callee, args);
				case TBlock(written):
					// Haxe's field holders (`var fh = p.pos; fh.x += v;`) are checked as the update they stand for.
					var statements = metal ? RustStructMutation.withoutFieldHolders(written) : written;
					// Every statement's result is discarded except the last one of a block used as a value.
					for (i in 0...statements.length)
						visit(statements[i], returnType, statement || i < statements.length - 1);
					return;
				case TMeta(_, inner) | TParenthesis(inner):
					// Wrappers keep whether their value is discarded.
					visit(inner, returnType, statement);
					return;
				case TWhile(condition, body, _):
					var loopVariable = desugaredArrayLoopVariable(body);
					if (loopVariable != null)
						loopVariableIds.set(loopVariable.id, true);
					visit(condition, returnType, false);
					visit(body, returnType, true);
					return;
				case TFor(loopVariable, iterator, body):
					loopVariableIds.set(loopVariable.id, true);
					visit(iterator, returnType, false);
					visit(body, returnType, true);
					return;
				case TIf(condition, thenExpr, elseExpr) if (statement):
					visit(condition, returnType, false);
					visit(thenExpr, returnType, true);
					if (elseExpr != null)
						visit(elseExpr, returnType, true);
					return;
				case TSwitch(subject, cases, defaultExpr) if (statement):
					visit(subject, returnType, false);
					for (c in cases) {
						for (value in c.values)
							visit(value, returnType, false);
						visit(c.expr, returnType, true);
					}
					if (defaultExpr != null)
						visit(defaultExpr, returnType, true);
					return;
				case TFunction(fn):
					for (arg in fn.args)
						parameterIds.set(arg.v.id, true);
					checkCapturedReassignments(fn.expr, [for (arg in fn.args) arg.v]);
					if (violation == null)
						visit(fn.expr, fn.t, isVoidType(fn.t));
					return;
				case TField({expr: TTypeExpr(_)}, _):
					// A static member access: the type expression is the receiver, not a runtime class value.
					return;
				case _:
			}
			if (violation == null)
				TypedExprTools.iter(e, child -> visit(child, returnType, false));
		}
		visit(root, returnType, returnType != null && isVoidType(returnType));
	}

	function checkCall(call:TypedExpr, callee:TypedExpr, args:Array<TypedExpr>):Void {
		var target = unwrap(callee);
		switch (target.expr) {
			case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (isArrayClass(ownerRef.get())):
				var element = arrayElementType(receiver.t);
				if (element != null && RustStructPolicy.isRustStructType(element)) {
					var name = fieldRef.get().name;
					if (name == "resize")
						return use('`Array.resize` on an `Array` of `@:rustStruct` values would create null elements; use `splice` to shorten it',
							call.pos);
					if (arrayIdentityMethods.indexOf(name) >= 0) {
						if (!metal)
							return use('`Array.$name` compares elements by identity, which a `@:rustStruct` value does not have', call.pos);
						if (deriveNames(structClass(element)).indexOf("PartialEq") < 0)
							return use('`Array.$name` on `@:rustStruct` values needs `@:rustDerive("PartialEq")`', call.pos);
					}
					if (name == "toString" || name == "join")
						return use('converting an `Array` of `@:rustStruct` values to String is not supported in this version', call.pos);
				}
				// Array's own generic methods (map, filter, ...) are runtime-implemented, not user generics.
				checkArgumentFlowForType(callee.t, args);
				return;
			case TField(_, FStatic(ownerRef, fieldRef)):
				var owner = ownerRef.get();
				var field = fieldRef.get();
				var ownerPath = owner.pack.concat([owner.name]).join(".");
				if (ownerPath == "Std" && field.name == "string" && args.length == 1 && RustStructPolicy.isRustStructType(args[0].t)) {
					if (!hasToString(args[0].t))
						return use('`Std.string` on a `@:rustStruct` value needs a `toString():String` method on the struct', call.pos);
					return;
				}
				if (ownerPath == "Std" && (field.name == "isOfType" || field.name == "is" || field.name == "downcast") && args.length > 0
					&& RustStructPolicy.isRustStructType(args[0].t))
					return use('`Std.${field.name}` tests the runtime class of a value, which a `@:rustStruct` value does not carry; its static type is already known',
						call.pos);
				if (ownerPath == "haxe.Log" && field.name == "trace" && args.length > 0 && RustStructPolicy.isRustStructType(args[0].t))
					return use('`trace` stores its argument as Dynamic, which a `@:rustStruct` value cannot be; trace `value.toString()` instead', // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
						args[0].pos);
				if (ownerPath == "Std" && field.name == "string" && args.length == 1 && isStructArray(args[0].t))
					return use('converting an `Array` of `@:rustStruct` values to String is not supported in this version', call.pos);
				if (field.params.length > 0 && anyArgumentMentionsStruct(args))
					return use('a `@:rustStruct` value cannot be passed to the generic function `${owner.name}.${field.name}` in this version (generic code may compare or box it)',
						call.pos);
			case TField(_, FInstance(_, _, fieldRef)) if (fieldRef.get().params.length > 0 && anyArgumentMentionsStruct(args)):
				return use('a `@:rustStruct` value cannot be passed to the generic method `${fieldRef.get().name}` in this version', call.pos);
			case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (metal && mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
				checkWritablePlace(receiver, call.pos);
				if (violation != null)
					return;
			case TField(_, FEnum(enumRef, _)) if (anyArgumentMentionsStruct(args)):
				return use('enum `${enumRef.get().name}` cannot carry a `@:rustStruct` value in this version', call.pos);
			case _:
		}
		checkArgumentFlowForType(callee.t, args);
	}

	/**
		Checks that a field write or a mutating method call through `target` changes a real value
		(haxe_rust-pfb4, metal only).

		Why
		- A struct read yields a copy. Rust accepts a write to a copy (`get(&v).x = 1.0`) without a
		  warning and then drops it, so every write must land in a value the program can see again.

		What
		- Accepted: `this` in a struct method, a local declared in this function (not a parameter or a
		  `for` loop variable; captured locals are checked by `checkCapturedReassignments`), and an
		  element of a local array that stays a plain `Vec`, each optionally followed by struct fields
		  (`ps[i].pos.x`).
		- Rejected, each with its own reason: parameters, loop variables, shared-array elements, fields
		  of class instances, static fields, and temporaries such as call results.
	**/
	function checkWritablePlace(target:TypedExpr, pos:Position):Void {
		var root = RustStructMutation.placeRoot(target);
		switch (root.expr) {
			case TConst(TThis):
			case TLocal(v):
				if (parameterIds.exists(v.id))
					return use('`@:rustStruct` parameter `${v.name}` cannot be changed: the caller passed a copy, so the change would be lost; copy it into a local first (`var copy = ${v.name};`)',
						pos);
				if (loopVariableIds.exists(v.id))
					return use('loop variable `${v.name}` is a copy of the array element, so changing it would change nothing; index the array instead (`items[i]`)',
						pos);
			case TArray(array, _):
				switch (unwrap(array).expr) {
					case TLocal(arrayLocal) if (ownedArrayIds.exists(arrayLocal.id)):
					case _:
						return use('only an element of a local array that stays a plain `Vec` can be changed in place (the array must not get a second name, be passed, returned, or captured); copy the element out, change it, and store it back',
							pos);
				}
			case TField(_, FStatic(_, _)):
				return use('a static `@:rustStruct` field cannot be changed in place in this version; assign a whole new value instead', pos);
			case TField(_, _):
				return use('a `@:rustStruct` field of a class instance cannot be changed in place in this version; assign a whole new value instead',
					pos);
			case _:
				return use('this `@:rustStruct` value is a temporary copy, so changing it would change nothing; store it in a local first', pos);
		}
	}

	/**
		Whether struct local `v` is the element of a `for` loop that Haxe's typer rewrote with generated
		`_g...` locals: `for (k => p in items)` gives `var p = _g_value;`, and `for (p in items.iterator())`
		gives `var p = _g.next();` or, inlined, `var p = _g_array[_g_current++];`. A program does not name
		its own locals `_g...`.
	**/
	static function isGeneratedLoopElement(v:TVar, init:TypedExpr):Bool {
		if (!RustStructPolicy.isRustStructType(v.t))
			return false;
		return switch (unwrap(init).expr) {
			case TLocal(source): StringTools.startsWith(source.name, "_g");
			case TArray(array, _):
				// `for (p in items.iterator())` with the array iterator inlined: `var p = _g_array[_g_current++];`
				switch (unwrap(array).expr) {
					case TLocal(source): StringTools.startsWith(source.name, "_g");
					case _: false;
				}
			case TCall(callee, []):
				switch (unwrap(callee).expr) {
					case TField(receiver, access) if (fieldAccessName(access) == "next"):
						switch (unwrap(receiver).expr) {
							case TLocal(source): StringTools.startsWith(source.name, "_g");
							case _: false;
						}
					case _: false;
				}
			case _: false;
		};
	}

	static function fieldAccessName(access:FieldAccess):String {
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field) | FAnon(field) | FClosure(_, field): field.get().name;
			case FDynamic(name): name;
			case FEnum(_, field): field.name;
		};
	}

	/**
		The element local of a `for (p in array)` loop after Haxe's typer rewrote it, or null.

		Haxe types `for (p in ps) body` over an `Array` as `var _g = 0; while (_g < ps.length) { var p =
		ps[_g]; ++_g; body }`. Its index local is generated (`_g...`) and advances right after the element
		is read; a hand-written copy-out loop (`var p = ps[i]; ... ps[i] = p; i++;`) does not have that
		shape, so it keeps the ordinary local rules.
	**/
	static function desugaredArrayLoopVariable(body:TypedExpr):Null<TVar> {
		var statements = switch (unwrap(body).expr) {
			case TBlock(exprs) if (exprs.length >= 2): exprs;
			case _: return null;
		};
		return switch (unwrap(statements[0]).expr) {
			case TVar(element, init) if (init != null && RustStructPolicy.isRustStructType(element.t)):
				switch (unwrap(init).expr) {
					case TArray(_, index):
						switch (unwrap(index).expr) {
							case TLocal(counter) if (StringTools.startsWith(counter.name, "_g")):
								switch (unwrap(statements[1]).expr) {
									case TUnop(OpIncrement, _, advanced):
										switch (unwrap(advanced).expr) {
											case TLocal(v) if (v.id == counter.id): element;
											case _: null;
										}
									case _: null;
								}
							case _: null;
						}
					case _: null;
				}
			case _: null;
		};
	}

	/**
		An in-place update (`ps[i].x += v`, `ps[i].n++`) reads its place and writes it back, so an array
		index in that place must have no side effects; a plain assignment or a mutating call evaluates the
		index once and has no such limit.
	**/
	function checkRepeatablePlace(target:TypedExpr, pos:Position):Void {
		switch (RustStructMutation.placeRoot(target).expr) {
			case TArray(_, index) if (!isLocalArithmetic(index)):
				use('the array index of an in-place update must be a local, a constant, or arithmetic on them; store it in a local first',
					index.pos);
			case _:
		}
	}

	/**
		A constant, a local, or arithmetic on them. An in-place update reads its place again for the new
		value, so its index is lowered twice; reading arrays or fields there would also count as extra uses
		of those values.
	**/
	static function isLocalArithmetic(e:TypedExpr):Bool {
		return switch (e.expr) {
			case TConst(_) | TLocal(_): true;
			case TParenthesis(inner) | TMeta(_, inner): isLocalArithmetic(inner);
			case TCast(inner, null): isLocalArithmetic(inner);
			case TBinop(OpAdd | OpSub | OpMult | OpDiv | OpMod | OpAnd | OpOr | OpXor | OpShl | OpShr | OpUShr, left, right):
				isLocalArithmetic(left) && isLocalArithmetic(right);
			case TUnop(OpNeg | OpNegBits, false, inner): isLocalArithmetic(inner);
			case _: false;
		};
	}

	function checkArgumentFlowForType(functionType:Type, args:Array<TypedExpr>):Void {
		switch (TypeTools.follow(functionType)) {
			case TFun(params, _):
				for (i in 0...args.length)
					if (i < params.length && violation == null)
						checkFlow(args[i], params[i].t);
			case _:
		}
	}

	/**
		A value flowing into a slot must not move a struct across an identity boundary: a struct (or a
		value containing one) may not enter Dynamic, Any, an anonymous structure, a type parameter, or
		`Null<T>`, and Dynamic/Any/generic values may not become a struct. `if`, `switch`, `try`, and
		block results are checked branch by branch, because their own type is often already the slot type.
	**/
	function checkFlow(value:TypedExpr, expected:Type):Void {
		if (violation != null || value == null || expected == null)
			return;
		switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner):
				return checkFlow(inner, expected);
			case TIf(_, thenExpr, elseExpr):
				checkFlow(thenExpr, expected);
				if (elseExpr != null)
					checkFlow(elseExpr, expected);
				return;
			case TSwitch(_, cases, defaultExpr):
				for (c in cases)
					checkFlow(c.expr, expected);
				if (defaultExpr != null)
					checkFlow(defaultExpr, expected);
				return;
			case TTry(tryExpr, catches):
				checkFlow(tryExpr, expected);
				for (c in catches)
					checkFlow(c.expr, expected);
				return;
			case TBlock(exprs) if (exprs.length > 0):
				return checkFlow(exprs[exprs.length - 1], expected);
			case _:
		}
		var actualStruct = structClass(value.t);
		var expectedStruct = structClass(expected);
		var expectedDisplay = TypeTools.toString(TypeTools.follow(expected));
		if (actualStruct != null) {
			if (isNullOfStruct(expected))
				return use('a `@:rustStruct` value cannot be stored as `Null<${actualStruct.name}>`: it has no null value', value.pos);
			if (expectedStruct != null && classTypeKey(expectedStruct) == classTypeKey(actualStruct))
				return;
			return use('a `@:rustStruct` value cannot be stored as `$expectedDisplay`: Dynamic, Any, anonymous, and generic slots need class identity', // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
				value.pos);
		}
		if (expectedStruct != null && isErasedSlot(value.t))
			return use('a `${TypeTools.toString(TypeTools.follow(value.t))}` value cannot become a `@:rustStruct` value: the struct type must be known statically',
				value.pos);
		if (RustStructPolicy.mentionsStructValue(value.t) && isErasedSlot(expected))
			return use('a value containing a `@:rustStruct` value cannot be stored as `$expectedDisplay`', value.pos);
		switch ([TypeTools.follow(value.t), TypeTools.follow(expected)]) {
			case [TFun(_, actualReturn), TFun(_, expectedReturn)] if (RustStructPolicy.mentionsStructValue(actualReturn)
				&& isErasedSlot(expectedReturn)):
				return use('a function returning a `@:rustStruct` value cannot be stored as one returning `${TypeTools.toString(TypeTools.follow(expectedReturn))}`',
					value.pos);
			case _:
		}
	}

	/**
		A struct local or parameter that a closure captures must not be reassigned: the compiler would
		have to share the variable through a runtime cell, which is the reference representation a struct
		avoids.
	**/
	function checkCapturedReassignments(body:TypedExpr, parameters:Array<TVar>):Void {
		if (body == null)
			return;
		var captured:Map<Int, Bool> = [];
		var reassigned:Map<Int, Position> = [];
		var changed:Map<Int, Position> = [];
		var changedThisInClosure:Null<Position> = null;
		var thisAliases:Map<Int, Bool> = [];
		function recordChange(target:TypedExpr, pos:Position, insideClosure:Bool):Void {
			switch (RustStructMutation.placeRoot(target).expr) {
				case TLocal(v) if (insideClosure && thisAliases.exists(v.id) && changedThisInClosure == null):
					changedThisInClosure = pos;
				case TLocal(v) if (RustStructPolicy.isRustStructType(v.t)):
					if (!changed.exists(v.id))
						changed.set(v.id, pos);
				case TConst(TThis) if (insideClosure && changedThisInClosure == null):
					changedThisInClosure = pos;
				case _:
			}
		}
		var declaredHere:Map<Int, Bool> = [];
		for (parameter in parameters)
			if (RustStructPolicy.isRustStructType(parameter.t))
				declaredHere.set(parameter.id, true);
		function scan(e:TypedExpr, insideClosure:Bool):Void {
			switch (e.expr) {
				case TVar(v, init) if (!insideClosure && RustStructPolicy.isRustStructType(v.t)):
					declaredHere.set(v.id, true);
					if (init != null && unwrap(init).expr.match(TConst(TThis)))
						thisAliases.set(v.id, true);
				case TLocal(v) if (insideClosure && RustStructPolicy.isRustStructType(v.t)):
					captured.set(v.id, true);
				case TBinop(OpAssign | OpAssignOp(_), target, _):
					switch (unwrap(target).expr) {
						case TLocal(v) if (RustStructPolicy.isRustStructType(v.t)):
							reassigned.set(v.id, e.pos);
						case _:
							if (isStructFieldAccess(target))
								recordChange(target, e.pos, insideClosure);
					}
				case TUnop(OpIncrement | OpDecrement, _, target) if (isStructFieldAccess(target)):
					recordChange(target, e.pos, insideClosure);
				case TBlock(statements):
					for (statement in RustStructMutation.withoutFieldHolders(statements))
						scan(statement, insideClosure);
					return;
				case TCall(callee, _):
					switch (unwrap(callee).expr) {
						case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
							recordChange(receiver, e.pos, insideClosure);
						case _:
					}
				case TFunction(fn):
					scan(fn.expr, true);
					return;
				case _:
			}
			TypedExprTools.iter(e, child -> scan(child, insideClosure));
		}
		scan(body, false);
		for (id in reassigned.keys())
			if (declaredHere.exists(id) && captured.exists(id))
				return use('a `@:rustStruct` local captured by a closure cannot be reassigned; copy it into a new local for the closure instead',
					reassigned.get(id));
		if (changedThisInClosure != null)
			return use('a closure cannot change `this` of a `@:rustStruct` value: the closure holds a copy', changedThisInClosure);
		for (id in changed.keys())
			if (declaredHere.exists(id) && captured.exists(id))
				return use('a `@:rustStruct` local captured by a closure cannot be changed: the closure holds a copy; copy it into a new local for the closure instead',
					changed.get(id));
	}

	// ---------------------------------------------------------------------------------------------
	// Type rules

	/**
		Why `type` cannot hold a struct value (a null slot or an unsupported type argument), or null when
		it can. `visitedTypedefs` stops recursive typedefs such as `typedef Tree = {children:Array<Tree>}`.
	**/
	function typeError(type:Type, inTypeArgument:Bool, visitedTypedefs:Map<String, Bool>):Null<String> {
		if (type == null)
			return null;
		switch (type) {
			case TAbstract(abstractRef, [inner]) if (isNullAbstract(abstractRef.get())):
				if (RustStructPolicy.isRustStructType(inner))
					return 'cannot have type `Null<${structClass(inner).name}>`: a `@:rustStruct` value has no null value';
				return typeError(inner, inTypeArgument, visitedTypedefs);
			case TMono(ref):
				var resolved = ref.get();
				return resolved == null ? null : typeError(resolved, inTypeArgument, visitedTypedefs);
			case TLazy(f):
				return typeError(f(), inTypeArgument, visitedTypedefs);
			case TType(typedefRef, _):
				var typedefType = typedefRef.get();
				var key = typedefType.module + ":" + typedefType.name;
				if (visitedTypedefs.exists(key))
					return null;
				var nextVisited = visitedTypedefs.copy();
				nextVisited.set(key, true);
				return typeError(TypeTools.follow(type, true), inTypeArgument, nextVisited);
			case TInst(classRef, params):
				var classType = classRef.get();
				if (RustStructPolicy.isRustStruct(classType))
					return inTypeArgument ? 'cannot use `${classType.name}` as a type argument: only `Array<${classType.name}>`'
						+ (metal ? ', `rust.Vec<${classType.name}>`,' : '') + ' and function types can hold a `@:rustStruct` value in this version' : null;
				var allowsStructElements = isArrayClass(classType) || isArrayIteratorClass(classType) || (metal && isRustVecClass(classType));
				for (param in params) {
					if (allowsStructElements && RustStructPolicy.isRustStructType(param) && !isNullWrapped(param))
						continue;
					var nested = typeError(param, true, visitedTypedefs);
					if (nested != null)
						return nested;
				}
				return null;
			case TAbstract(_, params) | TEnum(_, params):
				for (param in params) {
					var nested = typeError(param, true, visitedTypedefs);
					if (nested != null)
						return nested;
				}
				return null;
			case TFun(args, ret):
				for (arg in args) {
					var nested = typeError(arg.t, false, visitedTypedefs);
					if (nested != null)
						return nested;
				}
				return typeError(ret, false, visitedTypedefs);
			case TAnonymous(anonRef):
				for (field in anonRef.get().fields) {
					if (RustStructPolicy.isRustStructType(field.type))
						return 'cannot hold an anonymous structure with a `@:rustStruct` field in this version';
					var nested = typeError(field.type, false, visitedTypedefs);
					if (nested != null)
						return nested;
				}
				return null;
			case _:
				return null;
		}
	}

	/** Why a struct field of this type is not allowed, or null when it is (Int, Float, Bool, or an acyclic struct). **/
	function structFieldTypeError(type:Type, visiting:Map<String, Bool>):Null<String> {
		if (isNullWrapped(type))
			return 'cannot be nullable: a struct value has no null value';
		switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, []):
				var abstractType = abstractRef.get();
				if (abstractType.pack.length == 0 && (abstractType.name == "Int" || abstractType.name == "Float" || abstractType.name == "Bool"))
					return null;
			case TInst(classRef, []) if (RustStructPolicy.isRustStruct(classRef.get())):
				var key = classTypeKey(classRef.get());
				if (visiting.exists(key))
					return 'cannot contain its own struct type: the value would be infinitely large';
				var nextVisiting = visiting.copy();
				nextVisiting.set(key, true);
				for (field in storedFields(classRef.get())) {
					var nested = structFieldTypeError(field.type, nextVisiting);
					if (nested != null)
						return nested;
				}
				return null;
			case _:
		}
		return 'must be Int, Float, Bool, or another `@:rustStruct` class (got `${TypeTools.toString(type)}`)';
	}

	function containsFloat(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, []): abstractRef.get().name == "Float" && abstractRef.get().pack.length == 0;
			case TInst(classRef, []) if (RustStructPolicy.isRustStruct(classRef.get())):
				Lambda.exists(storedFields(classRef.get()), field -> containsFloat(field.type));
			case _: false;
		};
	}

	// ---------------------------------------------------------------------------------------------
	// Helpers

	function shape(message:String, pos:Position):Void {
		violate(StructShape, message, pos);
	}

	function use(message:String, pos:Position):Void {
		violate(StructUse, message, pos);
	}

	function violate(kind:RustStructViolationKind, message:String, pos:Position):Void {
		if (violation == null)
			violation = {kind: kind, message: message, pos: pos};
	}

	/** The stored (physical) instance fields of a class; computed `(get, never)` properties have no storage. **/
	static function storedFields(classType:ClassType):Array<ClassField> {
		var out:Array<ClassField> = [];
		for (field in classType.fields.get())
			switch (field.kind) {
				case FVar(read, write) if (!isComputedProperty(field, read, write)):
					out.push(field);
				case _:
			}
		return out;
	}

	static function isComputedProperty(field:ClassField, read:VarAccess, write:VarAccess):Bool {
		// Without `@:isVar`, a property whose read goes through a getter and whose write is absent or goes
		// through a setter has no storage (Haxe forbids direct field access in those accessors).
		return !field.meta.has(":isVar") && read.match(AccCall) && (write.match(AccNever) || write.match(AccNo) || write.match(AccCall));
	}

	/** The `@:rustStruct` class of `type`, looking through typedefs and `Null<T>`, or null. **/
	static function structClass(type:Null<Type>):Null<ClassType> {
		if (type == null)
			return null;
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _) if (RustStructPolicy.isRustStruct(classRef.get())): classRef.get();
			case _: null;
		};
	}

	/** Follows typedefs one step at a time and reports whether `Null<T>` appears on the way. **/
	static function isNullWrapped(type:Type):Bool {
		var current = type;
		for (_ in 0...64) {
			switch (current) {
				case TAbstract(abstractRef, [_]) if (isNullAbstract(abstractRef.get())):
					return true;
				case TMono(ref) if (ref.get() != null):
					current = ref.get();
				case TLazy(f):
					current = f();
				case TType(_, _):
					current = TypeTools.follow(current, true);
				case _:
					return false;
			}
		}
		return false;
	}

	static function isNullOfStruct(type:Type):Bool {
		return isNullWrapped(type) && structClass(type) != null;
	}

	/**
		Whether `type` erases a value's static type (Dynamic, Any, or a type parameter). A struct cannot
		enter such a slot, even inside a container: the value would have to be boxed with runtime identity.
		Anonymous structure types are not erased (`Iterator<Vec2>` is one); a struct value itself flowing
		into one is rejected by the direct rule in `checkFlow`.
	**/
	static function isErasedSlot(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TDynamic(_): true;
			case TAbstract(abstractRef, _): abstractRef.get().name == "Any" && abstractRef.get().pack.length == 0;
			case TInst(classRef, _): classRef.get().kind.match(KTypeParameter(_));
			case _: false;
		};
	}

	static function isAbstractOverStruct(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, _): RustStructPolicy.isRustStructType(abstractRef.get().type);
			case _: false;
		};
	}

	static function anyArgumentMentionsStruct(args:Array<TypedExpr>):Bool {
		return Lambda.exists(args, arg -> RustStructPolicy.mentionsStructValue(arg.t));
	}

	/** The simple trait names in `@:rustDerive`, read with the emitter's grammar (first parameter only). **/
	static function deriveNames(classType:Null<ClassType>):Array<String> {
		var names:Array<String> = [];
		if (classType == null)
			return names;
		for (entry in classType.meta.extract(":rustDerive")) {
			if (entry.params == null || entry.params.length == 0)
				continue;
			var values = switch (entry.params[0].expr) {
				case EConst(CString(value, _)): [value];
				case EArrayDecl(items): [for (item in items) switch (item.expr) {
						case EConst(CString(value, _)): value;
						case _: "";
					}];
				case _: [];
			};
			for (value in values) {
				var simple = StringTools.trim(value).split("::").pop();
				if (simple.length > 0)
					names.push(simple);
			}
		}
		return names;
	}

	/** Whether the struct defines `toString():String` with no parameters, which string conversion calls directly. **/
	static function hasToString(type:Type):Bool {
		var classType = structClass(type);
		if (classType == null)
			return false;
		for (field in classType.fields.get())
			if (field.name == "toString" && field.kind.match(FMethod(_)))
				switch (TypeTools.follow(field.type)) {
					case TFun([], ret) if (isStringType(ret)):
						return true;
					case _:
				}
		return false;
	}

	static function isStructFieldAccess(e:TypedExpr):Bool {
		return switch (unwrap(e).expr) {
			case TField(_, FInstance(ownerRef, _, _)): RustStructPolicy.isRustStruct(ownerRef.get());
			case _: false;
		};
	}

	static function thisFieldAssignment(statement:TypedExpr):Null<{field:String, value:TypedExpr}> {
		return switch (unwrap(statement).expr) {
			case TBinop(OpAssign, lhs, value):
				switch (unwrap(lhs).expr) {
					case TField(receiver, FInstance(_, _, fieldRef)) if (unwrap(receiver).expr.match(TConst(TThis))):
						{field: fieldRef.get().name, value: value};
					case _: null;
				}
			case _: null;
		};
	}

	static function mentionsThis(e:TypedExpr):Bool {
		var found = false;
		function scan(node:TypedExpr):Void {
			if (found)
				return;
			if (node.expr.match(TConst(TThis) | TConst(TSuper))) {
				found = true;
				return;
			}
			TypedExprTools.iter(node, scan);
		}
		scan(e);
		return found;
	}

	static function containsReturn(e:TypedExpr):Bool {
		var found = false;
		function scan(node:TypedExpr):Void {
			if (found)
				return;
			switch (node.expr) {
				case TReturn(_):
					found = true;
					return;
				case TFunction(_):
					return;
				case _:
			}
			TypedExprTools.iter(node, scan);
		}
		scan(e);
		return found;
	}

	static function functionBody(expr:Null<TypedExpr>):Null<TypedExpr> {
		if (expr == null)
			return null;
		return switch (expr.expr) {
			case TFunction(fn): fn.expr;
			case _: expr;
		};
	}

	static function unwrap(e:TypedExpr):TypedExpr {
		return switch (e.expr) {
			case TParenthesis(inner) | TMeta(_, inner): unwrap(inner);
			case _: e;
		};
	}

	static function isNullConstant(e:TypedExpr):Bool {
		return e.expr.match(TConst(TNull));
	}

	static function arrayElementType(type:Type):Null<Type> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, [element]) if (isArrayClass(classRef.get())): element;
			case _: null;
		};
	}

	static function isStructArray(type:Type):Bool {
		var element = arrayElementType(type);
		return element != null && RustStructPolicy.isRustStructType(element);
	}

	static function isVoidType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, []): abstractRef.get().name == "Void" && abstractRef.get().pack.length == 0;
			case _: false;
		};
	}

	static function isStringType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, []): classRef.get().name == "String" && classRef.get().pack.length == 0;
			case _: false;
		};
	}

	static function isNullAbstract(abstractType:AbstractType):Bool {
		return abstractType.name == "Null" && abstractType.pack.length == 0;
	}

	static function isArrayClass(classType:Null<ClassType>):Bool {
		return classType != null && classType.name == "Array" && classType.pack.length == 0;
	}

	static function isArrayIteratorClass(classType:Null<ClassType>):Bool {
		return classType != null && (classType.name == "ArrayIterator" || classType.name == "ArrayKeyValueIterator")
			&& classType.pack.join(".") == "haxe.iterators";
	}

	/** `rust.Vec<T>`; after typing `@:native("Vec")` empties its package, so the declaring module identifies it. **/
	static function isRustVecClass(classType:Null<ClassType>):Bool {
		return classType != null && classType.module == "rust.Vec" && classType.name == "Vec";
	}

	static function classTypeKey(classType:ClassType):String {
		return classType.module + ":" + classType.pack.concat([classType.name]).join(".");
	}
}
#end
