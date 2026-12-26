package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.rust.TypedFieldBodies;
import reflaxe.rust.facts.ClassShape;
import reflaxe.rust.facts.FactReadLog;
import reflaxe.rust.incremental.StartupCache;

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
	Why value-struct inference kept a class as an ordinary shared class (haxe_rust-bvhj).

	The report written with `-D rust_value_struct_inference_report` prints these as short ids, so a
	reader can group rejections without parsing messages.
**/
enum RustStructInferenceRule {
	/** The class extends another class. **/
	InferenceSuperclass;

	/** Another class of the compiled program extends this class. **/
	InferenceSubclass;

	/** The class implements an interface. **/
	InferenceInterface;

	/** Metadata that asks for a specific class shape or runtime entry (`@:keep`, `@:native`, or any Rust-specific class metadata). **/
	InferenceMetadata;

	/** The constructor or a method breaks a declaration rule of `@:rustStruct` (`HXRS-RUST-STRUCT-SHAPE`). **/
	InferenceShape;

	/** A use that could observe identity, null, Dynamic storage, or reflection (`HXRS-RUST-STRUCT-USE`). **/
	InferenceUse;

	/** A field holds a class that inference rejected, or the class contains itself. **/
	InferenceFieldType;

	/** Library or framework code (outside the application sources) names the class in a declaration. **/
	InferenceLibraryReference;

	/** `Type.resolveClass` names the class with a constant string. **/
	InferenceReflectionName;

	/** Code looks up classes by a name computed at run time, so every class may be reached. **/
	InferenceComputedReflectionName;

	/** A rejected use names no class; every candidate is rejected to stay safe. **/
	InferenceUnattributed;
}

/** One class that looked like an inferred value struct but stays a shared class, with its first reason. **/
typedef RustStructInferenceRejection = {
	var classType:ClassType;
	var rule:RustStructInferenceRule;
	var message:String;
	var pos:Position;
}

/**
	The result of value-struct inference: accepted classes and rejected candidates, in declaration order.
	`rejectLate` rejects more classes and returns the updated result (null when inference did not run).
**/
typedef RustStructInference = {
	var accepted:Array<ClassType>;
	var rejected:Array<RustStructInferenceRejection>;
	var rejectLate:Null<Array<RustStructInferenceRejection>->RustStructInference>;
}

/**
	One user class's body walk in value-struct inference (step 9b). The walk runs against a layer over the
	run as it stood after the signature walks, so the unit depends only on the class, the candidate set
	and the rejections made before the body walks. `RustStructValidator.replayBodyUnit` adds it to the
	shared run, in class order.
**/
private typedef RustStructBodyUnit = {
	/** The rejections the walk made, in the order it made them (each class's first reason only). **/
	var rejections:Array<RustStructInferenceRejection>;

	/** Index writes accepted while no array holding their classes shrinks; see `checkIndexedWrite`. **/
	var guardedWrites:Array<{classes:Array<ClassType>, pos:Position}>;

	/** The first `pop`, `shift`, or `splice` on an array holding each candidate, in walk order. **/
	var shrinkSites:Array<{key:String, pos:Position}>;
}

/**
	A body-walk unit as `RustStructValidator.bodyWalkCache` keeps it between compile-server requests
	(step 9b-3): classes by key, so a later request's run gives them back as its own `ClassType` values.
**/
private typedef SavedRustStructBodyUnit = {
	var rejections:Array<{key:String, rule:RustStructInferenceRule, message:String, pos:Position}>;
	var guardedWrites:Array<{keys:Array<String>, pos:Position}>;
	var shrinkSites:Array<{key:String, pos:Position}>;
}

/**
	The bookkeeping of one inference run: the current candidates and the first rejection of each.

	Why / What / How
	- In inference mode a rule violation does not stop the walk. It rejects the candidate classes the
	  violation is about and the walk continues, so one walk finds a reason for every candidate.
	- `reject` keeps the first reason for each class. `remaining` lists candidates not rejected yet,
	  in declaration order, so results do not depend on map iteration order.
**/
private class RustStructInferenceRun {
	/**
		Set for one class's body walk (step 9b, `layer`): the run it reads through to. A layer shares the
		base's candidates and keeps only its own rejections, so making one copies nothing.
	**/
	final base:Null<RustStructInferenceRun>;

	public final order:Array<ClassType>;
	final candidates:Map<String, ClassType>;
	final rejections:Map<String, RustStructInferenceRejection> = [];

	/**
		This run's own rejections, in the order they were made. A layer's list does not include the base's,
		so only code that runs with the base installed may read it (`rejectFieldTypeChanges`).
	**/
	public final rejectionOrder:Array<String> = [];

	public function new(?base:RustStructInferenceRun) {
		this.base = base;
		order = base == null ? [] : base.order;
		candidates = base == null ? [] : base.candidates;
	}

	public function addCandidate(classType:ClassType):Void {
		if (base != null)
			throw "internal error: a value-struct body-walk layer cannot add candidates";
		var key = RustStructPolicy.classKey(classType);
		if (candidates.exists(key))
			return;
		candidates.set(key, classType);
		order.push(classType);
	}

	function isRejected(key:String):Bool {
		return rejections.exists(key) || (base != null && base.isRejected(key));
	}

	/** Whether `classType` is a candidate that no rule has rejected yet. **/
	public function isOpen(classType:ClassType):Bool {
		var key = RustStructPolicy.classKey(classType);
		return candidates.exists(key) && !isRejected(key);
	}

	public function isCandidate(classType:ClassType):Bool {
		return candidates.exists(RustStructPolicy.classKey(classType));
	}

	public function reject(classType:ClassType, rule:RustStructInferenceRule, message:String, pos:Position):Void {
		var key = RustStructPolicy.classKey(classType);
		if (!candidates.exists(key) || isRejected(key))
			return;
		rejections.set(key, {classType: classType, rule: rule, message: message, pos: pos});
		rejectionOrder.push(key);
	}

	public function rejectAllOpen(rule:RustStructInferenceRule, message:String, pos:Position):Void {
		for (classType in remaining())
			reject(classType, rule, message, pos);
	}

	public function remaining():Array<ClassType> {
		return [for (classType in order) if (!isRejected(RustStructPolicy.classKey(classType))) classType];
	}

	/** The candidate with class key `key`, or null. **/
	public function candidate(key:String):Null<ClassType> {
		return candidates.get(key);
	}

	public function rejection(key:String):RustStructInferenceRejection {
		var own = rejections.get(key);
		return own != null || base == null ? own : base.rejection(key);
	}

	/**
		A run for one class's body walk (step 9b) that reads through to this one: what the walk rejects
		stays in the layer (`ownRejections`). This run must not change while the layer is in use.
	**/
	public function layer():RustStructInferenceRun {
		return new RustStructInferenceRun(this);
	}

	/** A separate run with this run's candidates and rejections (the test-only whole walk). **/
	public function copy():RustStructInferenceRun {
		if (base != null)
			throw "internal error: a value-struct body-walk layer cannot be copied";
		var copy = new RustStructInferenceRun();
		for (classType in order)
			copy.addCandidate(classType);
		for (key in rejectionOrder) {
			copy.rejections.set(key, rejections.get(key));
			copy.rejectionOrder.push(key);
		}
		return copy;
	}

	/** This run's own rejections, in the order they were made. **/
	public function ownRejections():Array<RustStructInferenceRejection> {
		return [for (key in rejectionOrder) rejections.get(key)];
	}

	public function rejectedInDeclarationOrder():Array<RustStructInferenceRejection> {
		if (base != null)
			throw "internal error: a value-struct body-walk layer does not list the base's rejections";
		return [
			for (classType in order) {
				var found = rejections.get(RustStructPolicy.classKey(classType));
				if (found != null) found;
			}
		];
	}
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

	- Inference (haxe_rust-bvhj): `infer` applies the same rules to ordinary immutable classes that
	  did not opt in. A violation there is not an error; it keeps the class an ordinary shared class.
	  Inferred classes may also hold enum abstracts and value enums (haxe_rust-weqr,
	  `isInferredCloneFieldType`); such a class lowers to a `Clone` struct instead of a `Copy` one. In
	  metal a class that holds a String stays shared (`holdsString`): a metal String copy allocates.

	How
	- `validate` checks declarations, then every signature, then every body, and returns the first
	  violation (or null). It does nothing unless some class opts in, so programs without structs pay one
	  metadata scan.
	- `infer` runs after `validate` succeeded. It selects candidates, installs them in
	  `RustStructPolicy` so every rule treats them as structs, and walks the program once in inference
	  mode: each violation names the struct classes it is about (`use(message, pos, types, classes)`) and
	  rejects those that are candidates, and the walk does not stop. A final fixed point rejects a
	  candidate whose field holds a rejected class, and re-checks the field-assignment rule for classes
	  that just became ordinary classes. Removing a candidate cannot create a new use violation of
	  another class: every use rule depends only on the class it is about.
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

	/** Class metadata that keeps an ordinary class out of inference: it asks for a runtime entry or a fixed shape. **/
	static final inferenceBlockingMeta = [":keep", ":expose", ":rtti", ":native", ":coreApi", ":generic", ":rustStruct"];

	final metal:Bool;
	final reportAt:Position->Bool;
	final mutation = new RustStructMutation();
	var violation:Null<RustStructViolation> = null;

	/** The inference run, or null when checking explicit `@:rustStruct` classes (first violation is the error). **/
	var inference:Null<RustStructInferenceRun> = null;

	/** The callee of the `Type.resolveClass` call being checked, so the walk does not treat it as a function value. **/
	var checkedReflectionCallee:Null<TypedExpr> = null;

	/** Locals that are function parameters or `for` loop variables, seen so far in the class's walk. **/
	var parameterIds:Map<Int, Bool> = [];
	var loopVariableIds:Map<Int, Bool> = [];

	/** Local arrays of the function being checked that stay a plain `Vec` (`LocalArrayOwnershipAnalyzer`). **/
	var ownedArrayIds:Map<Int, Bool> = [];

	/** The body of the member function being checked, for rules that need the whole function. **/
	var currentFunctionBody:Null<TypedExpr> = null;

	/**
		Whether a String copy is a reference-count increment: Strings are shared text (`HxString`, the
		portable default), not a Rust `String` (metal, or `-D rust_string_non_nullable`). Only then may an
		inferred struct hold Strings.
	**/
	final cheapStringCopies:Bool;

	function new(metal:Bool, reportAt:Position->Bool, cheapStringCopies:Bool = false) {
		this.metal = metal;
		this.reportAt = reportAt;
		this.cheapStringCopies = cheapStringCopies;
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
		// The complete set of explicit structs lets every later struct check compare type paths.
		RustStructPolicy.setExplicit([for (classType in classes) if (RustStructPolicy.isExplicitRustStruct(classType)) classType]);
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

	/**
		Finds the ordinary classes that can lower to a plain Rust `Copy` struct without `@:rustStruct`
		(haxe_rust-bvhj).

		Why
		- Every Haxe class instance is a shared, locked reference (`HxRef<T>`). For a small immutable
		  class (a vector, a point, a range) that costs an allocation, a lock, and an atomic count for
		  each value, while handwritten Rust uses a `Copy` struct. When all fields are `final`, a copy and
		  a shared reference behave the same way unless the program looks at identity, null, Dynamic
		  storage, or reflection. The compiler can check for those uses itself.

		What
		- A candidate is an application class (not library or framework code) with a constructor, at
		  least one field, only `final` Int/Float/Bool fields, String, enum abstract, or value-enum fields
		  (haxe_rust-weqr; enum fields make it a `Clone` struct, and String-holding fields reject it at the
		  declaration step, see `holdsString`), or fields of another candidate or
		  `@:rustStruct` class, no superclass, no subclass in the compiled program, no interface, no type
		  parameters, and no metadata that asks for a runtime entry or a fixed shape. It also needs a
		  straight-line constructor, as for `@:rustStruct`. The `final class` keyword is not needed: the
		  real condition is that no class of this program extends it.
		- Every `HXRS-RUST-STRUCT-USE` rule rejects the candidates it is about. So do a declaration in
		  library code that names the class, `Type.resolveClass` with the class name as a constant, and
		  (for every candidate) a class lookup by a computed name or `haxe.Unserializer`.
		- Returns the accepted classes and, for each rejected candidate, its first reason.

		How
		- Runs only after `validate` passed, so explicit structs are already valid; violations that are
		  only about explicit structs are ignored here. `RustStructPolicy` holds the candidate set while
		  the rules run and is cleared again before returning; the caller installs the accepted set.
		- `isExcluded` lets the compiler keep classes with a special role (the main class) out.
		- `rejectLate` on the result rejects classes that representation analysis later finds crossing
		  Dynamic (a use these rules missed) without walking the program again.
	**/
	public static function infer(moduleTypes:Array<ModuleType>, metal:Bool, reportAt:Position->Bool, isExcluded:ClassType->Bool,
			cheapStringCopies:Bool, isKept:ClassType->Bool):RustStructInference {
		var classes:Array<ClassType> = [];
		var enums:Array<EnumType> = [];
		var abstracts:Array<AbstractType> = [];
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(classRef):
					var classType = classRef.get();
					if (classType != null)
						classes.push(classType);
				case TEnumDecl(enumRef):
					var enumType = enumRef.get();
					if (enumType != null)
						enums.push(enumType);
				case TAbstract(abstractRef):
					var abstractType = abstractRef.get();
					if (abstractType != null)
						abstracts.push(abstractType);
				case TTypeDecl(_):
			}
		}
		var validator = new RustStructValidator(metal, reportAt, cheapStringCopies);
		var run = new RustStructInferenceRun();
		validator.inference = run;

		// Candidates: application classes whose declaration has the value-struct shape. Field types may
		// name other such classes, so drop classes whose fields name a class that is not one (a fixed point).
		var userClasses = [for (classType in classes) if (reportAt(classType.pos)) classType];
		var shaped:Map<String, ClassType> = [];
		for (classType in userClasses)
			if (!isExcluded(classType) && hasValueClassShape(classType))
				shaped.set(RustStructPolicy.classKey(classType), classType);
		var changed = true;
		while (changed) {
			var dropped = [for (key => classType in shaped) if (!fieldsNameOnly(classType, shaped)) key];
			for (key in dropped)
				shaped.remove(key);
			changed = dropped.length > 0;
		}
		for (classType in userClasses)
			if (shaped.exists(RustStructPolicy.classKey(classType)))
				run.addCandidate(classType);
		if (run.order.length == 0)
			return validator.inferenceResult();

		// Declaration rules: supertypes, subclasses, metadata, methods, and the constructor.
		var subclassed:Map<String, Bool> = [];
		for (classType in classes) {
			var superRef = classType.superClass;
			while (superRef != null) {
				var superType = superRef.t.get();
				subclassed.set(RustStructPolicy.classKey(superType), true);
				superRef = superType.superClass;
			}
		}
		for (classType in run.order)
			validator.checkCandidateDeclaration(classType, subclassed.exists(RustStructPolicy.classKey(classType)));
		validator.rejectFieldTypeChanges();

		if (run.remaining().length > 0) {
			RustStructPolicy.setInferred(run.remaining());
			// The walks treat this set as structs, including candidates the checks below reject (step 9b-3).
			var installed = [
				for (classType in run.remaining()) {
					var key = RustStructPolicy.classKey(classType);
					key + "=" + RustStructPolicy.structKindAnswer(key);
				}
			];
			validator.clearMentionCache();
			reflaxe.rust.CompilePhaseTimes.mark("    value-struct inference: candidates and declarations");
			for (enumType in enums)
				validator.checkEnum(enumType);
			reflaxe.rust.CompilePhaseTimes.mark("      uses: enums");
			for (classType in classes)
				if (!reportAt(classType.pos))
					validator.checkLibraryReferences(classType);
			reflaxe.rust.CompilePhaseTimes.mark("      uses: library classes");
			for (abstractType in abstracts)
				validator.checkAbstractUnderlying(abstractType);
			reflaxe.rust.CompilePhaseTimes.mark("      uses: abstracts");
			for (classType in userClasses)
				validator.checkClassSignatures(classType);
			reflaxe.rust.CompilePhaseTimes.mark("      uses: signatures");
			// Each class's bodies are walked on their own (step 9b), then replayed in class order. A class's
			// saved walk stands in for it while its reads hold (step 9b-3, `bodyWalkCache`).
			var input = inferenceInputDigest(classes, run, installed);
			FactReadLog.dropUnits(bodyWalkCache.name + ":");
			RustStructPolicy.beginCandidateView(input);
			var units = [for (classType in userClasses) validator.walkClassBodyOrReuse(classType, run, input, isKept)];
			var whole = splitCheck() ? validator.walkBodiesWhole(userClasses, run) : null;
			RustStructPolicy.endCandidateView();
			for (unit in units)
				validator.replayBodyUnit(unit);
			reflaxe.rust.CompilePhaseTimes.mark("      uses: bodies");
			validator.rejectShrinkableIndexedWrites();
			if (whole != null)
				compareSplitWalk(run, whole);
			reflaxe.rust.CompilePhaseTimes.mark("    value-struct inference: uses");
			validator.rejectFieldTypeChanges();
		}
		RustStructPolicy.setInferred([]);
		return validator.inferenceResult();
	}

	/**
		The current result, with `rejectLate` bound to this run so the compiler can reject more classes
		without walking the program again.
	**/
	function inferenceResult():RustStructInference {
		return {
			accepted: inference.remaining(),
			rejected: inference.rejectedInDeclarationOrder(),
			rejectLate: rejectLate
		};
	}

	/**
		Rejects classes found after inference (a Dynamic crossing that representation analysis recorded),
		then reruns only the field fixed point. Removing a class cannot create a new use violation of
		another class (see the class comment), so the program walk is not repeated.
	**/
	function rejectLate(late:Array<RustStructInferenceRejection>):RustStructInference {
		for (rejection in late)
			inference.reject(rejection.classType, rejection.rule, rejection.message, rejection.pos);
		rejectFieldTypeChanges();
		RustStructPolicy.setInferred([]);
		return inferenceResult();
	}

	/**
		Whether an application class has the declaration shape of an inferred value struct: an ordinary
		non-generic class with a constructor and at least one stored field, where every stored field is a
		plain `final` field of type Int, Float, Bool, String, an enum abstract over one of those, a value
		enum (`isValueEnum`), or a class without type parameters (checked later against the other
		candidates). Classes without this shape are not candidates and are not reported.
	**/
	static function hasValueClassShape(classType:ClassType):Bool {
		if (classType.isInterface || classType.isExtern || classType.isAbstract || classType.params.length > 0 || classType.constructor == null
			|| RustStructPolicy.isExplicitRustStruct(classType))
			return false;
		if (!classType.kind.match(KNormal))
			return false;
		var stored = storedFields(classType);
		if (stored.length == 0)
			return false;
		for (field in stored) {
			switch (field.kind) {
				case FVar(AccNormal, AccCtor) if (field.isFinal):
				case _:
					return false;
			}
			if (isNullWrapped(field.type) && !isNullableString(field.type))
				return false;
			switch (TypeTools.follow(field.type)) {
				case TAbstract(abstractRef, []):
					var abstractType = abstractRef.get();
					if (!(abstractType.pack.length == 0 && (abstractType.name == "Int" || abstractType.name == "Float" || abstractType.name == "Bool"))
						&& !isInferredCloneFieldType(field.type))
						return false;
				case TInst(_, []):
				case TEnum(_, []):
					if (!isInferredCloneFieldType(field.type))
						return false;
				case _:
					return false;
			}
		}
		return true;
	}

	/**
		Whether an inferred value struct may hold a field of this non-class type besides Int, Float, and Bool
		(haxe_rust-weqr): a String, an enum abstract over Int, Float, Bool, or String, or a value enum. These
		are immutable values without identity, like the scalars, and Rust can clone them, so a struct that
		holds one is a `Clone` struct (`RustStructPolicy.isCloneStruct`). Explicit `@:rustStruct` classes
		keep the `Copy`-only field rule. A class with such a field is a candidate, so in metal the report can
		say why it stays shared: `checkCandidateDeclaration` rejects every field that `holdsString`.
	**/
	static function isInferredCloneFieldType(type:Type):Bool {
		return isNullableString(type) || isValuePayloadType(type, []);
	}

	/**
		Whether `type` is `Null<String>`. With shared String text (`HxString`) a String is already nullable,
		so `Null<String>` has the same representation and is as much a value as `String`. With Rust `String`s
		every String-holding class is rejected anyway (`holdsString`).
	**/
	static function isNullableString(type:Type):Bool {
		if (!isNullWrapped(type))
			return false;
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, []): isStringClass(classRef.get());
			case _: false;
		};
	}

	/**
		Whether an enum constructor argument (or an inferred struct field) of this type is a plain value: Int,
		Float, Bool, String, an enum abstract over one of them, or a value enum. `Null<T>` is not.
	**/
	static function isValuePayloadType(type:Type, visiting:Map<String, Bool>):Bool {
		if (isNullWrapped(type))
			return false;
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, []):
				var abstractType = abstractRef.get();
				if (abstractType.pack.length == 0 && (abstractType.name == "Int" || abstractType.name == "Float" || abstractType.name == "Bool"))
					true;
				else if (RustStructPolicy.isEnumAbstract(abstractType))
					switch (TypeTools.follow(abstractType.type)) {
						case TAbstract(underlyingRef, []):
							var underlying = underlyingRef.get();
							underlying.pack.length == 0 && (underlying.name == "Int" || underlying.name == "Float" || underlying.name == "Bool");
						case TInst(underlyingRef, []): isStringClass(underlyingRef.get());
						case _: false;
					}
				else
					false;
			case TInst(classRef, []): isStringClass(classRef.get());
			case TEnum(enumRef, []): isValueEnum(enumRef.get(), visiting);
			case _: false;
		};
	}

	/**
		Whether a Haxe enum is a plain value that an inferred struct can hold (haxe_rust-weqr).

		Why / What / How
		- Haxe enums lower to Rust enums that derive `Clone`, `Debug`, and `PartialEq`, and a field read
		  already clones them, so storing one in a struct changes nothing observable. The rule stays narrow:
		  no type parameters, not extern, not a runtime-backed enum (`haxe.io.Error`), and every constructor
		  argument is a plain value (`isValuePayloadType`), so the struct holds no shared reference.
		- The enum also needs a constructor the struct's `__hx_zeroed()` placeholder can build without
		  recursion (`RustStructPolicy.zeroConstructor`). A recursive enum, directly or through another
		  enum, is rejected outright.
	**/
	static function isValueEnum(enumType:EnumType, visiting:Map<String, Bool>):Bool {
		if (enumType.isExtern || enumType.params.length > 0)
			return false;
		var key = enumType.pack.concat([enumType.name]).join(".");
		if (key == "haxe.io.Error")
			return false;
		// A recursive enum (directly, or through another enum) is not a plain value: cloning it deep-copies
		// the whole structure, and its zero value cannot be built without recursion (haxe_rust-weqr).
		if (visiting.exists(key))
			return false;
		var nextVisiting = visiting.copy();
		nextVisiting.set(key, true);
		for (name in enumType.names)
			switch (TypeTools.follow(enumType.constructs.get(name).type)) {
				case TFun(args, _):
					for (arg in args)
						if (!isValuePayloadType(arg.t, nextVisiting))
							return false;
				case _:
			}
		return RustStructPolicy.zeroConstructor(enumType) != null;
	}

	static function isStringClass(classType:ClassType):Bool {
		return classType.pack.length == 0 && classType.name == "String";
	}

	/** Whether every class-typed stored field of `classType` (other than String) names an explicit struct or a class in `shaped`. **/
	static function fieldsNameOnly(classType:ClassType, shaped:Map<String, ClassType>):Bool {
		for (field in storedFields(classType))
			switch (TypeTools.follow(field.type)) {
				case TInst(fieldClassRef, _) if (!isStringClass(fieldClassRef.get())):
					var fieldClass = fieldClassRef.get();
					if (!RustStructPolicy.isExplicitRustStruct(fieldClass) && !shaped.exists(RustStructPolicy.classKey(fieldClass)))
						return false;
				case _:
			}
		return true;
	}

	/**
		Rejects a candidate whose declaration breaks a value-struct rule: a superclass, a subclass in the
		compiled program, an interface, blocking metadata, a dynamic or async method, or a constructor
		that is not straight-line (see `constructorShapeError`).
	**/
	function checkCandidateDeclaration(classType:ClassType, hasSubclass:Bool):Void {
		var name = classType.name;
		function reject(rule:RustStructInferenceRule, message:String, pos:Position):Void {
			inference.reject(classType, rule, message, pos);
		}
		if (classType.superClass != null)
			return reject(InferenceSuperclass, 'class `$name` extends `' + classType.superClass.t.get().name + "`", classType.pos);
		if (hasSubclass)
			return reject(InferenceSubclass, 'another class extends `$name`', classType.pos);
		if (classType.interfaces.length > 0)
			return reject(InferenceInterface, 'class `$name` implements `' + classType.interfaces[0].t.get().name + "`", classType.pos);
		for (entry in classType.meta.get())
			if (inferenceBlockingMeta.indexOf(entry.name) >= 0 || StringTools.startsWith(entry.name, ":rust")
				|| StringTools.startsWith(entry.name, ":haxeMetal") || unsupportedClassMeta.indexOf(entry.name) >= 0)
				return reject(InferenceMetadata, "`@" + entry.name + '` on `$name` asks for an ordinary class', entry.pos);
		for (field in classType.fields.get())
			switch (field.kind) {
				case FMethod(kind):
					if (kind.match(MethDynamic))
						return reject(InferenceShape, "method `" + field.name + '` of `$name` is dynamic', field.pos);
					for (entry in field.meta.get())
						if (unsupportedMethodMeta.indexOf(entry.name) >= 0 || mutatingMeta.indexOf(entry.name) >= 0)
							return reject(InferenceMetadata, "`@" + entry.name + "` on method `" + field.name + '` of `$name`', entry.pos);
				case FVar(_, _):
			}
		// Shared String text (`HxString`, the portable default) copies with a reference-count increment. A
		// Rust `String` (metal, or `-D rust_string_non_nullable`) allocates on each copy (haxe_rust-rs4h).
		if (!cheapStringCopies)
			for (field in storedFields(classType))
				if (holdsString(field.type, []))
					return reject(InferenceFieldType,
						"field `" + field.name + '` of `$name` holds a String: Strings here are Rust `String`s, and each copy allocates, so a struct copy would cost more than sharing one object',
						field.pos);
		var shapeError = constructorShapeError(classType, classType.constructor.get());
		if (shapeError != null)
			return reject(InferenceShape, shapeError.message, shapeError.pos);
	}

	/**
		Whether a field of this type holds a String: a String, an enum abstract over String, or an enum with a
		String in some constructor argument (directly or through another enum).

		Why / What / How
		- Haxe Strings are safe in a struct (immutable, compared by value). A portable String is
		  `hxrt::string::HxString`, shared immutable text, so a copy is a reference-count increment and
		  portable structs may hold Strings (haxe_rust-j7q4). A metal String is a Rust `String`: each copy
		  allocates, and the struct measured up to 2x slower than the shared class when its elements are
		  iterated or a local is reused (`docs/value-structs.md`). Metal inference keeps such classes shared,
		  with this reason in the report, until metal reuse sites borrow instead of cloning (haxe_rust-rs4h).
		- Nested classes need no case here: a class that holds a String is rejected, and the field fixed point
		  then rejects every class that holds it.
	**/
	static function holdsString(type:Type, visiting:Map<String, Bool>):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, []): isStringClass(classRef.get());
			case TAbstract(abstractRef, []) if (RustStructPolicy.isEnumAbstract(abstractRef.get())): holdsString(abstractRef.get().type, visiting);
			case TEnum(enumRef, []):
				var enumType = enumRef.get();
				var key = enumType.pack.concat([enumType.name]).join(".");
				if (visiting.exists(key))
					false;
				else {
					var nextVisiting = visiting.copy();
					nextVisiting.set(key, true);
					var found = false;
					for (name in enumType.names)
						switch (TypeTools.follow(enumType.constructs.get(name).type)) {
							case TFun(args, _):
								for (arg in args)
									if (holdsString(arg.t, nextVisiting))
										found = true;
							case _:
						}
					found;
				}
			case _: false;
		};
	}

	/**
		Runs the value-struct fixed point: rejects every open candidate whose stored field holds a class
		that is no longer a struct, or that contains itself, and re-checks the field-assignment rule
		(`checkOwnerFields`) for each class that just stopped being a candidate, until nothing changes.

		Why
		- A rejected class stays a shared reference, so a struct that stores it would not be `Copy`.
		- `checkOwnerFields` only runs for ordinary classes. A rejected candidate becomes one, so its
		  constructor must assign the struct fields it still has before any other use of `this`.
	**/
	function rejectFieldTypeChanges():Void {
		var checkedOwners:Map<String, Bool> = [];
		var changed = true;
		while (changed) {
			changed = false;
			RustStructPolicy.setInferred(inference.remaining());
			clearMentionCache();
			for (classType in inference.remaining()) {
				for (field in storedFields(classType)) {
					var fieldError = structFieldTypeError(field.type, [RustStructPolicy.classKey(classType) => true]);
					if (fieldError != null) {
						switch (TypeTools.follow(field.type)) {
							case TInst(fieldClassRef, _) if (inference.isCandidate(fieldClassRef.get()) && !inference.isOpen(fieldClassRef.get())):
								fieldError = "holds `" + fieldClassRef.get().name + "`, which stays a shared class";
							case _:
						}
						inference.reject(classType, InferenceFieldType, "field `" + field.name + "` of `" + classType.name + '` $fieldError', field.pos);
						changed = true;
						break;
					}
				}
			}
			RustStructPolicy.setInferred(inference.remaining());
			clearMentionCache();
			for (key in inference.rejectionOrder.copy()) {
				if (checkedOwners.exists(key))
					continue;
				checkedOwners.set(key, true);
				var before = inference.rejectionOrder.length;
				checkOwnerFields(inference.rejection(key).classType);
				if (inference.rejectionOrder.length != before)
					changed = true;
			}
		}
	}

	/**
		Rejects candidates named in a declaration of library or framework code: that code is not walked,
		so its uses of the class are unknown.
	**/
	function checkLibraryReferences(classType:ClassType):Void {
		var members = classType.fields.get().concat(classType.statics.get());
		if (classType.constructor != null)
			members.push(classType.constructor.get());
		var types:Array<Type> = [for (member in members) member.type];
		if (classType.superClass != null)
			types.push(TInst(classType.superClass.t, classType.superClass.params));
		for (iface in classType.interfaces)
			types.push(TInst(iface.t, iface.params));
		for (type in types)
			for (candidate in openCandidatesIn([type], null))
				inference.reject(candidate, InferenceLibraryReference, "`" + classType.pack.concat([classType.name]).join(".") + "` (library code) names `" + candidate.name + "`",
					classType.pos);
	}

	/** Rejects a candidate that is the underlying type of an abstract: abstract casts are not supported for struct values. **/
	function checkAbstractUnderlying(abstractType:AbstractType):Void {
		for (candidate in openCandidatesIn([abstractType.type], null))
			inference.reject(candidate, InferenceUse, "abstract `" + abstractType.name + "` wraps `" + candidate.name + "`; an abstract over a struct is not supported",
				abstractType.pos);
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
				return shape("`@" + entry.name + "` is not supported on a `@:rustStruct` class in this version", entry.pos);

		for (field in classType.fields.get()) {
			switch (field.kind) {
				case FVar(read, write):
					if (isComputedProperty(field, read, write)) {
						var computedError = typeError(field.type, false, []);
						if (computedError != null)
							return shape("property `" + field.name + '` $computedError', field.pos);
						continue;
					}
					if (!field.isFinal && !metal)
						return shape("field `" + field.name + '` of `@:rustStruct` class `$name` is mutable: a mutable struct field follows Rust value semantics (each copy changes on its own), so it needs the metal profile',
							field.pos);
					var plainField = read.match(AccNormal) && (field.isFinal ? write.match(AccCtor) : write.match(AccNormal));
					if (!plainField)
						return shape(metal ? "field `" + field.name + '` of `@:rustStruct` class `$name` must be a plain `final` or `var` field (or a `(get, never)` property)' : "field `" + field.name + '` of `@:rustStruct` class `$name` must be a plain `final` field (or a `(get, never)` property): struct values are immutable',
							field.pos);
					var fieldError = structFieldTypeError(field.type, [classTypeKey(classType) => true]);
					if (fieldError != null)
						return shape("field `" + field.name + '` of `@:rustStruct` class `$name` $fieldError', field.pos);
				case FMethod(kind):
					if (kind.match(MethDynamic))
						return shape('`@:rustStruct` class `$name` cannot have dynamic methods', field.pos);
					for (entry in field.meta.get())
						if (unsupportedMethodMeta.indexOf(entry.name) >= 0 || !metal && mutatingMeta.indexOf(entry.name) >= 0)
							return shape("`@" + entry.name + "` is not supported on a `@:rustStruct` method in this version", entry.pos);
					if (metal) {
						var mutating = mutation.isMutating(classType, field.name);
						for (entry in field.meta.get())
							if (mutatingMeta.indexOf(entry.name) >= 0 && !mutating)
								return shape("method `" + field.name + '` of `@:rustStruct` class `$name` is marked `@' + entry.name + "` but never changes a field of `this`",
									entry.pos);
						if (mutating && kind.match(MethInline))
							return shape("mutating method `" + field.name + '` of `@:rustStruct` class `$name` cannot be `inline`: Haxe would inline it on a copy of the receiver, so the change would be lost',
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
				{
					violate(StructDeriveArity, '`@:rustDerive` takes one parameter: a trait name or an array of trait names', entry.pos, null, null);
					return;
				}
		var pos = entries.length > 0 ? entries[0].pos : classType.pos;
		var hasFloat = Lambda.exists(storedFields(classType), field -> containsFloat(field.type));
		for (derive in derived) {
			if (allowedDerives.indexOf(derive) < 0)
				return shape('`@:rustDerive("$derive")` is not supported on a `@:rustStruct` class; allowed: ' + allowedDerives.join(", "), pos);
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
						return shape('`@:rustDerive("$derive")` on `$name` needs the same derive on `' + nested.name + "` (field `" + field.name + "`)", pos);
				}
		}
	}

	function checkConstructorShape(classType:ClassType, ctor:ClassField):Void {
		var error = constructorShapeError(classType, ctor);
		if (error != null)
			shape(error.message, error.pos);
	}

	/**
		Why the constructor of a struct class cannot build the value directly, or null: every stored field
		must be assigned exactly once by a top-level `this.field = value;` statement whose value does not
		read `this`, other statements must not use `this`, and nothing may return early. Shared by the
		explicit check and inference.
	**/
	static function constructorShapeError(classType:ClassType, ctor:ClassField):Null<{message:String, pos:Position}> {
		var ctorExpr = TypedFieldBodies.read(classType, ctor);
		var body = functionBody(ctorExpr);
		if (body == null)
			return null;
		var statements = switch (body.expr) {
			case TBlock(exprs): exprs;
			case _: [body];
		};
		var assigned:Map<String, Bool> = [];
		for (statement in statements) {
			var assignment = thisFieldAssignment(statement);
			if (assignment != null) {
				if (assigned.exists(assignment.field))
					return {message: "the `@:rustStruct` constructor assigns field `" + assignment.field + "` more than once", pos: statement.pos};
				assigned.set(assignment.field, true);
				if (mentionsThis(assignment.value))
					return {message: 'a `@:rustStruct` constructor cannot read `this` before the value exists', pos: assignment.value.pos};
				if (containsReturn(assignment.value))
					return {message: 'a `@:rustStruct` constructor cannot return early', pos: assignment.value.pos};
			} else {
				if (mentionsThis(statement))
					return {message: 'a `@:rustStruct` constructor may use `this` only as `this.field = value;` statements', pos: statement.pos};
				if (containsReturn(statement))
					return {message: 'a `@:rustStruct` constructor cannot return early', pos: statement.pos};
			}
		}
		for (field in storedFields(classType))
			if (!assigned.exists(field.name))
				return {message: "the `@:rustStruct` constructor must assign field `" + field.name + "`", pos: ctor.pos};
		return null;
	}

	/** Haxe enums lower to Rust enums deriving Clone and PartialEq; a struct payload is not supported yet. **/
	function checkEnum(enumType:EnumType):Void {
		for (name in enumType.names) {
			var construct = enumType.constructs.get(name);
			switch (TypeTools.follow(construct.type)) {
				case TFun(args, _):
					for (arg in args)
						if (mentions(arg.t))
							if (use("enum constructor `" + enumType.name + '.$name` cannot carry a `@:rustStruct` value in this version', construct.pos,
								[arg.t]))
								return;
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
					if (fieldError != null && use("field `" + field.name + '` $fieldError', field.pos, [field.type]))
						return;
				case FMethod(_):
					switch (TypeTools.follow(field.type)) {
						case TFun(args, ret):
							for (arg in args) {
								var argError = typeError(arg.t, false, []);
								if (argError != null && use("parameter `" + arg.name + "` of `" + field.name + '` $argError', field.pos, [arg.t]))
									return;
							}
							var returnError = typeError(ret, false, []);
							if (returnError != null && use("the return type of `" + field.name + '` $returnError', field.pos, [ret]))
								return;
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
			if (member.kind.match(FVar(_, _)) && RustStructPolicy.isRustStructType(member.type)
				&& TypedFieldBodies.read(classType, member) == null)
				if (use("static field `" + member.name + "` of a `@:rustStruct` type needs an initializer: it would otherwise be null", member.pos,
					[member.type]))
					return;
		if (structFields.length == 0)
			return;
		var structFieldTypes = [for (field in structFields) field.type];
		if (classType.superClass != null) {
			use("class `" + classType.name + "` cannot store a `@:rustStruct` field while it extends another class in this version: the base constructor could observe the field before it is assigned",
				structFields[0].pos, structFieldTypes);
			return;
		}
		if (classType.constructor == null) {
			use("field `" + structFields[0].name + "` holds a `@:rustStruct` value, so `" + classType.name + "` needs a constructor that assigns it (a struct has no null value)",
				structFields[0].pos, structFieldTypes);
			return;
		}
		var body = functionBody(TypedFieldBodies.read(classType, classType.constructor.get()));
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
			if (containsReturn(statement)) {
				use("`" + classType.name + "`'s constructor can return before it assigns its `@:rustStruct` field(s); assign them before any early return (a struct has no null value)",
					statement.pos, structFieldTypes);
				return;
			}
		}
		for (field in structFields)
			if (!assigned.exists(field.name))
				if (use("field `" + field.name + "` holds a `@:rustStruct` value, so `" + classType.name + "`'s constructor must assign it before any other use of `this` (a struct has no null value)",
					field.pos, [field.type]))
					return;
	}

	// ---------------------------------------------------------------------------------------------
	// Bodies

	/**
		Step 9b-3: each user class's body walk, kept between compile-server requests. Reads: the typing mark,
		`shape` of the class and of each class whose member list the walk reads (`noteMemberListRead`),
		and `struct-inference-input`.
	**/
	@:persistent static var bodyWalkCache(default, null):StartupCache<SavedRustStructBodyUnit> = StartupCaches.register(new StartupCache("structs",
		"value-struct body walk", describeSavedBodyUnit));

	/**
		The `struct-inference-input` answer: counts and a digest of the explicit structs, the candidates, the
		set installed for the walks and the candidates still open when they start, the last two with their
		kind. A digest keeps the read log's rows short on large programs.
	**/
	static function inferenceInputDigest(classes:Array<ClassType>, run:RustStructInferenceRun, installed:Array<String>):String {
		var explicit = [for (classType in classes) if (RustStructPolicy.isExplicitRustStruct(classType)) RustStructPolicy.classKey(classType)];
		explicit.sort(Reflect.compare);
		var candidates = [for (classType in run.order) RustStructPolicy.classKey(classType)];
		candidates.sort(Reflect.compare);
		var open = [
			for (classType in run.remaining()) {
				var key = RustStructPolicy.classKey(classType);
				key + "=" + RustStructPolicy.structKindAnswer(key);
			}
		];
		open.sort(Reflect.compare);
		var sortedInstalled = installed.copy();
		sortedInstalled.sort(Reflect.compare);
		var listed = "explicit " + explicit.join(",") + "; candidates " + candidates.join(",") + "; installed " + sortedInstalled.join(",")
			+ "; open " + open.join(",");
		return explicit.length + "+" + candidates.length + "+" + sortedInstalled.length + "+" + open.length + " "
			+ haxe.crypto.Md5.encode(listed).substr(0, 12);
	}

	/**
		The classes whose `shape` the body walk being saved has recorded, or null when no walk is being
		saved (a reused unit, the test-only whole walk, the signature walks, explicit validation).
	**/
	static var memberListsNoted:Null<Map<String, Bool>> = null;

	/**
		Records `shape` of a class whose member list the body walk reads (`Reflect.field` with a constant
		name, a struct's `toString`, a struct's stored fields): dead-code elimination can change the list
		without Haxe typing either class again. Only a `structs:` unit being saved records it, once per
		class.
	**/
	static function noteMemberListRead(classType:Null<ClassType>):Void {
		if (classType == null || memberListsNoted == null)
			return;
		var key = RustStructPolicy.classKey(classType);
		if (memberListsNoted.exists(key))
			return;
		memberListsNoted.set(key, true);
		ClassShape.record(classType);
	}

	/** The walk of `classType`: the saved one when it still holds, else a new walk that is saved. **/
	function walkClassBodyOrReuse(classType:ClassType, base:RustStructInferenceRun, input:String, isKept:ClassType->Bool):RustStructBodyUnit {
		var unitKey = StartupCache.classUnitKey(classType);
		var unit = bodyWalkCache.unitName(unitKey);
		// A generic instance or abstract implementation has no stable typing mark of its own; a class that
		// dead-code elimination removed has no `shape` answer.
		var neverReuse = classType.kind.match(KGenericInstance(_, _) | KAbstractImpl(_)) || !isKept(classType);
		var saved = bodyWalkCache.lookup(unit, classType, neverReuse);
		FactReadLog.beginUnit(bodyWalkCache.name, unitKey);
		var result:RustStructBodyUnit;
		if (saved != null) {
			FactReadLog.adopt(saved.reads);
			result = restoreBodyUnit(unit, saved.summary, base);
			bodyWalkCache.stage(unit, classType, saved.summary, saved.reads, false);
		} else {
			if (!neverReuse)
				ClassShape.record(classType);
			FactReadLog.record(StructInferenceInput, "*", input);
			if (FactReadLog.enabled)
				memberListsNoted = [];
			result = walkClassBody(classType, base);
			memberListsNoted = null;
			bodyWalkCache.stage(unit, classType, saveBodyUnit(result), FactReadLog.unitReadsCopy(unit), false);
		}
		FactReadLog.endUnit();
		return result;
	}

	static function saveBodyUnit(unit:RustStructBodyUnit):SavedRustStructBodyUnit {
		return {
			rejections: [
				for (rejection in unit.rejections)
					{key: RustStructPolicy.classKey(rejection.classType), rule: rejection.rule, message: rejection.message, pos: rejection.pos}
			],
			guardedWrites: [
				for (write in unit.guardedWrites)
					{keys: [for (classType in write.classes) RustStructPolicy.classKey(classType)], pos: write.pos}
			],
			shrinkSites: unit.shrinkSites.copy()
		};
	}

	/**
		A saved unit with this request's classes. Every class it names is a candidate: the saved
		`struct-inference-input` answer, which lists the candidates, held.
	**/
	static function restoreBodyUnit(unit:String, saved:SavedRustStructBodyUnit, run:RustStructInferenceRun):RustStructBodyUnit {
		function classOf(key:String):ClassType {
			var classType = run.candidate(key);
			if (classType == null) {
				StartupCaches.forget();
				haxe.macro.Context.error('internal compiler error: the saved value-struct body walk `$unit` names `$key`, which is not a candidate now; please report this',
					haxe.macro.Context.currentPos());
			}
			return classType;
		}
		return {
			rejections: [
				for (rejection in saved.rejections)
					{classType: classOf(rejection.key), rule: rejection.rule, message: rejection.message, pos: rejection.pos}
			],
			guardedWrites: [for (write in saved.guardedWrites) {classes: [for (key in write.keys) classOf(key)], pos: write.pos}],
			shrinkSites: saved.shrinkSites.copy()
		};
	}

	/** One line per saved fact, for the incremental check's comparison of a saved and a fresh walk. **/
	static function describeSavedBodyUnit(saved:SavedRustStructBodyUnit):String {
		function at(pos:Position):String {
			var info = haxe.macro.Context.getPosInfos(pos);
			return info.file + ":" + info.min + "-" + info.max;
		}
		var lines = [for (rejection in saved.rejections) "reject " + rejection.key + " " + rejection.rule + " at " + at(rejection.pos) + ": " + rejection.message];
		for (write in saved.guardedWrites)
			lines.push("guarded write " + write.keys.join(",") + " at " + at(write.pos));
		for (site in saved.shrinkSites)
			lines.push("shrink " + site.key + " at " + at(site.pos));
		return lines.join("\n");
	}

	/**
		Walks one user class's bodies against a layer over `base` (step 9b). What the walk finds stays in
		the returned unit until `replayBodyUnit`; `base` does not change until every unit is made.

		Why the replay gives today's result: the walk reads the run only to skip classes that are no
		longer open (`isOpen`, `remaining`, `openCandidatesIn`), and `reject` keeps a class's first
		reason. A unit made from the earlier state makes the same calls plus calls about classes that an
		earlier class already rejected, which change nothing when replayed in class order.
	**/
	function walkClassBody(classType:ClassType, base:RustStructInferenceRun):RustStructBodyUnit {
		var unitRun = base.layer();
		startBodyWalk(unitRun);
		checkClassBodies(classType);
		var unit:RustStructBodyUnit = {
			rejections: unitRun.ownRejections(),
			guardedWrites: guardedWrites,
			shrinkSites: [for (key in shrinkOrder) {key: key, pos: shrinkSites.get(key)}]
		};
		startBodyWalk(base);
		return unit;
	}

	/** Adds one class's walk to the shared run; called in class order. **/
	function replayBodyUnit(unit:RustStructBodyUnit):Void {
		for (rejection in unit.rejections)
			inference.reject(rejection.classType, rejection.rule, rejection.message, rejection.pos);
		for (write in unit.guardedWrites)
			guardedWrites.push(write);
		for (site in unit.shrinkSites)
			if (!shrinkSites.exists(site.key)) {
				shrinkSites.set(site.key, site.pos);
				shrinkOrder.push(site.key);
			}
	}

	/** Points the walk at `run` with no walk state: no index writes, shrink sites, or known locals. **/
	function startBodyWalk(run:RustStructInferenceRun):Void {
		inference = run;
		guardedWrites = [];
		shrinkSites = [];
		shrinkOrder = [];
		parameterIds = [];
		loopVariableIds = [];
	}

	/**
		`-D reflaxe_rust_startup_split_check` (test only): the body walk also runs the earlier way, as one
		walk over every class, and the two results must be equal. The value `fault` drops the last
		rejection of the split walk, to show that the comparison can fail.
	**/
	static function splitCheck():Bool {
		return haxe.macro.Context.defined("reflaxe_rust_startup_split_check");
	}

	/** The earlier body walk on a copy of `base`, as one walk over every class, up to the shrink rule. **/
	function walkBodiesWhole(classes:Array<ClassType>, base:RustStructInferenceRun):RustStructInferenceRun {
		var whole = base.copy();
		startBodyWalk(whole);
		for (classType in classes)
			checkClassBodies(classType);
		rejectShrinkableIndexedWrites();
		startBodyWalk(base);
		return whole;
	}

	/** Stops with an internal compiler error when the split walk's rejections differ from the whole walk's. **/
	static function compareSplitWalk(split:RustStructInferenceRun, whole:RustStructInferenceRun):Void {
		function describe(run:RustStructInferenceRun, count:Int):Array<String> {
			return [
				for (rejection in run.ownRejections().slice(0, count)) {
					var location = haxe.macro.PositionTools.toLocation(rejection.pos);
					RustStructPolicy.classKey(rejection.classType) + " " + rejection.rule + " " + location.file + ":"
						+ location.range.start.line + " " + rejection.message;
				}
			];
		}
		var splitCount = split.rejectionOrder.length;
		if (haxe.macro.Context.definedValue("reflaxe_rust_startup_split_check") == "fault" && splitCount > 0)
			splitCount--;
		var a = describe(split, splitCount);
		var b = describe(whole, whole.rejectionOrder.length);
		var length = a.length > b.length ? a.length : b.length;
		for (index in 0...length)
			if (a[index] != b[index])
				haxe.macro.Context.error("internal compiler error: value-struct inference walked class by class differs from the whole walk at rejection " + (index + 1) + ": `"
					+ (a[index] == null ? "(none)" : a[index]) + '` instead of `' + (b[index] == null ? "(none)" : b[index]) + '`; please report this',
					haxe.macro.Context.currentPos());
	}

	function checkClassBodies(classType:ClassType):Void {
		// Nothing of the previous class's last function may leak into this class's field initializers, so a
		// class's walk depends only on the class (step 9b walks each class on its own).
		currentFunctionBody = null;
		ownedArrayIds = [];
		enterWriteScope(null);
		var members = classType.fields.get().concat(classType.statics.get());
		if (classType.constructor != null) {
			if (RustStructPolicy.isRustStruct(classType))
				checkStructConstructorBody(classType, classType.constructor.get());
			else
				members.push(classType.constructor.get());
		}
		for (field in members) {
			var expr = TypedFieldBodies.read(classType, field);
			if (expr == null)
				continue;
			switch (field.kind) {
				case FVar(_, _):
					enterWriteScope(expr);
					checkFlow(expr, field.type);
					checkUses(expr, field.type);
				case FMethod(_):
					if (metal && RustStructPolicy.isRustStruct(classType) && mutation.isMutating(classType, field.name)) {
						var closureRead = closureReadingThis(expr);
						if (closureRead != null
							&& use("a closure in mutating method `" + field.name + "` of a `@:rustStruct` value cannot read `this`: it holds a copy that later changes do not reach; copy the fields it needs into locals first",
								closureRead, null, [classType]))
							return;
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
	function changedStructLocalRead(body:TypedExpr):Null<{pos:Position, type:Type}> {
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
						case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (RustStructPolicy.isRustStructRef(ownerRef)
							&& mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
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
		var found:Null<{pos:Position, type:Type}> = null;
		function scanReads(e:TypedExpr):Void {
			if (found != null)
				return;
			switch (e.expr) {
				case TVar(v, _):
					declaredInside.set(v.id, true);
				case TLocal(v) if (changed.exists(v.id) && !declaredInside.exists(v.id)):
					found = {pos: e.pos, type: v.t};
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
	function outerStructLocalChange(body:TypedExpr):Null<{pos:Position, type:Type}> {
		var declaredInside:Map<Int, Bool> = [];
		var found:Null<{pos:Position, type:Type}> = null;
		function changes(target:TypedExpr, pos:Position):Void {
			if (found != null)
				return;
			switch (RustStructMutation.placeRoot(target).expr) {
				case TLocal(v) if (RustStructPolicy.isRustStructType(v.t) && !declaredInside.exists(v.id)):
					found = {pos: pos, type: v.t};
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
						case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (RustStructPolicy.isRustStructRef(ownerRef)
							&& mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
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
	function checkStructConstructorBody(classType:ClassType, ctor:ClassField):Void {
		var ctorExpr = TypedFieldBodies.read(classType, ctor);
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
					// Inference also checks the assigned value against the field type, so a Dynamic value
					// cannot become a field that holds another candidate.
					if (inference != null && assignment != null) {
						var field = Lambda.find(storedFields(classType), stored -> stored.name == assignment.field);
						if (field != null)
							checkFlow(assignment.value, field.type);
					}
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
				enterWriteScope(expr);
				checkUses(expr, null);
		}
	}

	/** Records `fn`'s parameters and the local arrays of its body that stay a plain `Vec`. **/
	function enterFunction(fn:TFunc):Void {
		currentFunctionBody = fn.expr;
		enterWriteScope(fn.expr);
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
			var methodReference = e.expr.match(TField(_, _)) && isFunctionType(e.t);
			// Any reference to a shrinking Array method counts, not only a direct call: a stored method value
			// (`var p = a.shift; p();`) shrinks the array just the same (haxe_rust-bvhj).
			if (methodReference)
				switch (e.expr) {
					case TField(receiver, FInstance(ownerRef, _, fieldRef) | FClosure({c: ownerRef}, fieldRef)) if (ownerRef.toString() == "Array"):
						noteArrayShrink(receiver, fieldRef.get().name, e.pos);
					case _:
				}
			var expressionError = discarded || methodReference || !mentions(e.t) ? null : typeError(e.t, false, []);
			if (expressionError != null && !isNullConstant(e) && use('this expression $expressionError', e.pos, [e.t]))
				return;
			switch (e.expr) {
				case TConst(TNull) if (structClass(e.t) != null):
					if (use('a `@:rustStruct` value cannot be null', e.pos, [e.t]))
						return;
				case TBinop(OpEq | OpNotEq, left, right) if (structClass(left.t) != null || structClass(right.t) != null):
					if (!metal) {
						if (use('`==` and `!=` compare Haxe class instances by identity, which a `@:rustStruct` value does not have; compare its fields instead',
							e.pos, [left.t, right.t]))
							return;
					} else {
						var structType = structClass(structClass(left.t) != null ? left.t : right.t);
						if (deriveNames(structType).indexOf("PartialEq") < 0
							&& use('`==` on a `@:rustStruct` value needs `@:rustDerive("PartialEq")` (metal compares struct values field by field)',
								e.pos, [left.t, right.t]))
							return;
					}
				case TBinop(OpAssign | OpAssignOp(_), lhs, rhs):
					if (inference != null)
						checkIndexedWrite(lhs, rhs, e.pos);
					if (isStructFieldAccess(lhs)) {
						if (!metal) {
							if (use('a `@:rustStruct` field cannot be assigned after construction: struct values are immutable', e.pos, null,
								[fieldOwner(lhs)]))
								return;
						} else {
							checkWritablePlace(lhs, e.pos);
							if (violation == null && e.expr.match(TBinop(OpAssignOp(_), _, _)))
								checkRepeatablePlace(lhs, e.pos);
							if (violation != null)
								return;
						}
					}
					checkFlow(rhs, lhs.t);
				case TUnop(OpIncrement | OpDecrement, _, target) if (isStructFieldAccess(target)):
					if (!metal) {
						if (use('a `@:rustStruct` field cannot be modified after construction: struct values are immutable', e.pos, null,
							[fieldOwner(target)]))
							return;
					} else {
						checkWritablePlace(target, e.pos);
						if (violation == null)
							checkRepeatablePlace(target, e.pos);
						if (violation != null)
							return;
					}
				case TField(_, FClosure(owner, fieldRef)) if (owner != null && RustStructPolicy.isRustStructRef(owner.c)
					&& mutation.isMutating(owner.c.get(), fieldRef.get().name)):
					if (use("mutating method `" + fieldRef.get().name + "` of a `@:rustStruct` value cannot be used as a function value: calling it later would change a copy",
						e.pos, null, [owner.c.get()]))
						return;
				case TBinop(OpAdd, left, right) if (isStringType(e.t)):
					for (operand in [left, right])
						if (RustStructPolicy.isRustStructType(operand.t) && !hasToString(operand.t)
							&& use('converting a `@:rustStruct` value to String needs a `toString():String` method on the struct', operand.pos,
								[operand.t]))
							return;
				case TVar(v, init):
					var localError = mentions(v.t) ? typeError(v.t, false, []) : null;
					if (localError != null && use("local `" + v.name + '` $localError', e.pos, [v.t]))
						return;
					if (init != null)
						checkFlow(init, v.t);
					if (init != null && metal && isGeneratedLoopElement(v, init))
						loopVariableIds.set(v.id, true);
				case TReturn(value) if (value != null && returnType != null):
					checkFlow(value, returnType);
				case TThrow(value) if (mentions(value.t)):
					if (use('a `@:rustStruct` value cannot be thrown: exceptions are stored as Dynamic', e.pos, [value.t])) // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
						return;
				case TTry(_, catches):
					for (c in catches)
						if (mentions(c.v.t)
							&& use('a `@:rustStruct` type cannot be caught: catching tests the runtime type of a Dynamic value', e.pos, [c.v.t])) // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
							return;
					for (c in catches) {
						var changedInCatch = outerStructLocalChange(c.expr);
						if (changedInCatch != null
							&& use('a `@:rustStruct` local declared outside a `catch` block cannot be changed inside it in this version; store the new value after the `try` statement instead',
								changedInCatch.pos, [changedInCatch.type]))
							return;
						var readInCatch = changedStructLocalRead(c.expr);
						if (readInCatch != null
							&& use('a `@:rustStruct` local that this function changes cannot be read inside a `catch` block in this version; copy the value into a local before the `try` statement',
								readInCatch.pos, [readInCatch.type]))
							return;
					}
				case TCast(value, _) if (isAbstractOverStruct(e.t) || isAbstractOverStruct(value.t)):
					if (use('an abstract over a `@:rustStruct` class is not supported in this version', e.pos, [e.t, value.t]))
						return;
				case TCast(value, _) if (mentions(value.t) || mentions(e.t)):
					if (use('a `@:rustStruct` value cannot be cast', e.pos, [value.t, e.t]))
						return;
				case TTypeExpr(TClassDecl(classRef)) if (RustStructPolicy.isRustStructRef(classRef)):
					if (use('a `@:rustStruct` class cannot be used as a runtime value (reflection and type tests need class identity)', e.pos, null,
						[classRef.get()]))
						return;
				case TObjectDecl(fields):
					for (field in fields)
						if (mentions(field.expr.t)
							&& use('an anonymous structure cannot hold a `@:rustStruct` value in this version', field.expr.pos, [field.expr.t]))
							return;
				case TArrayDecl(values):
					var element = arrayElementType(e.t);
					if (element != null)
						for (value in values)
							checkFlow(value, element);
				case TNew(classRef, params, args):
					var created = classRef.get();
					if (inference != null && isUnserializerClass(created))
						rejectComputedReflection('`haxe.Unserializer` creates class instances from names in its input', e.pos);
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
				case TField({expr: TTypeExpr(_)}, access):
					// A static member access: the type expression is the receiver, not a runtime class value.
					if (inference != null && e != checkedReflectionCallee)
						checkReflectionReference(access, e.pos);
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
			case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (ownerRef.toString() == "Array"):
				var element = arrayElementType(receiver.t);
				if (inference != null && element != null && mentions(element))
					noteArrayShrink(receiver, fieldRef.get().name, call.pos);
				if (element != null && RustStructPolicy.isRustStructType(element)) {
					var name = fieldRef.get().name;
					if (name == "resize"
						&& use('`Array.resize` on an `Array` of `@:rustStruct` values would create null elements; use `splice` to shorten it',
							call.pos, [element]))
						return;
					if (arrayIdentityMethods.indexOf(name) >= 0) {
						if (!metal) {
							if (use('`Array.$name` compares elements by identity, which a `@:rustStruct` value does not have', call.pos, [element]))
								return;
						} else if (deriveNames(structClass(element)).indexOf("PartialEq") < 0
							&& use('`Array.$name` on `@:rustStruct` values needs `@:rustDerive("PartialEq")`', call.pos, [element]))
							return;
					}
					if ((name == "toString" || name == "join")
						&& use('converting an `Array` of `@:rustStruct` values to String is not supported in this version', call.pos, [element]))
						return;
				}
				// Array's own generic methods (map, filter, ...) are runtime-implemented, not user generics.
				checkArgumentFlowForType(callee.t, args);
				return;
			case TField(_, FStatic(ownerRef, fieldRef)):
				// `toString()` prints the owner's type path without building the complete class value; the
				// field is read only for the few owners these rules name, or for a struct argument.
				var ownerPath = ownerRef.toString();
				var namedOwner = ownerPath == "Std" || ownerPath == "haxe.Log" || ownerPath == "Type" || ownerPath == "Reflect";
				// Inference also looks at the result: a generic call can produce a struct value its arguments
				// never mention (`get<T>(i):T` returning a stored Dynamic as `V`).
				var genericResult = inference != null && mentions(call.t);
				if (!namedOwner && ownerPath != "haxe.Unserializer" && !anyArgumentMentionsStruct(args) && !genericResult)
					return checkArgumentFlowForType(callee.t, args);
				var field = fieldRef.get();
				if (inference != null) {
					if (ownerPath == "Reflect")
						checkReflectedField(field.name, args, call.pos);
					if (ownerPath == "Type" && field.name == "resolveClass") {
						checkedReflectionCallee = target;
						checkResolveClassName(args, call.pos);
					} else if (ownerPath == "haxe.Unserializer") {
						checkedReflectionCallee = target;
						rejectComputedReflection('`haxe.Unserializer` creates class instances from names in its input', call.pos);
					}
				}
				if (ownerPath == "Std" && field.name == "string" && args.length == 1 && RustStructPolicy.isRustStructType(args[0].t)) {
					if (!hasToString(args[0].t))
						use('`Std.string` on a `@:rustStruct` value needs a `toString():String` method on the struct', call.pos, [args[0].t]);
					return;
				}
				if (ownerPath == "Std" && (field.name == "isOfType" || field.name == "is" || field.name == "downcast") && args.length > 0
					&& RustStructPolicy.isRustStructType(args[0].t)
					&& use("`Std." + field.name + "` tests the runtime class of a value, which a `@:rustStruct` value does not carry; its static type is already known",
						call.pos, [args[0].t]))
					return;
				if (ownerPath == "haxe.Log" && field.name == "trace" && args.length > 0 && RustStructPolicy.isRustStructType(args[0].t)
					&& use('`trace` stores its argument as Dynamic, which a `@:rustStruct` value cannot be; trace `value.toString()` instead', // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
						args[0].pos, [args[0].t]))
					return;
				if (ownerPath == "Std" && field.name == "string" && args.length == 1 && isStructArray(args[0].t)
					&& use('converting an `Array` of `@:rustStruct` values to String is not supported in this version', call.pos, [args[0].t]))
					return;
				if (field.params.length > 0 && anyArgumentMentionsStruct(args)
					&& use("a `@:rustStruct` value cannot be passed to the generic function `" + ownerRef.get().name + "." + field.name + "` in this version (generic code may compare or box it)",
						call.pos, [for (arg in args) arg.t]))
					return;
				if (genericResult && field.params.length > 0
					&& use("the generic function `" + ownerRef.get().name + "." + field.name + "` returns a value of a struct type here; generic code may produce it from a boxed or null value",
						call.pos, [call.t]))
					return;
			case TField(_, FInstance(_, _, fieldRef)) if (anyArgumentMentionsStruct(args) && fieldRef.get().params.length > 0):
				if (use("a `@:rustStruct` value cannot be passed to the generic method `" + fieldRef.get().name + "` in this version", call.pos,
					[for (arg in args) arg.t]))
					return;
			case TField(_, FInstance(_, _, fieldRef)) if (inference != null && mentions(call.t) && fieldRef.get().params.length > 0):
				if (use("the generic method `" + fieldRef.get().name + "` returns a value of a struct type here; generic code may produce it from a boxed or null value",
					call.pos, [call.t]))
					return;
			case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (metal && RustStructPolicy.isRustStructRef(ownerRef)
				&& mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
				checkWritablePlace(receiver, call.pos);
				if (violation != null)
					return;
			case TField(_, FEnum(enumRef, _)) if (anyArgumentMentionsStruct(args)):
				if (use("enum `" + enumRef.get().name + "` cannot carry a `@:rustStruct` value in this version", call.pos, [for (arg in args) arg.t]))
					return;
			case _:
		}
		checkArgumentFlowForType(callee.t, args);
	}

	/**
		`Type.resolveClass(name)` in inference mode: a constant name rejects the candidate with that
		runtime name (`pack.Name`, without the module); any other name may reach every class, so it
		rejects all candidates.
	**/
	function checkResolveClassName(args:Array<TypedExpr>, pos:Position):Void {
		var name = args.length == 1 ? constantString(args[0]) : null;
		if (name == null)
			return rejectComputedReflection('`Type.resolveClass` with a name computed at run time can find any class', pos);
		for (candidate in inference.remaining())
			if (candidate.pack.concat([candidate.name]).join(".") == name)
				inference.reject(candidate, InferenceReflectionName, '`Type.resolveClass("$name")` looks up `' + candidate.name + "` by name", pos);
	}

	/**
		A reference to `Type.resolveClass` or `haxe.Unserializer` that is not a checked call (for example
		`var find = Type.resolveClass;`): the names it will see are unknown, so every candidate is rejected.
	**/
	function checkReflectionReference(access:FieldAccess, pos:Position):Void {
		switch (access) {
			case FStatic(ownerRef, fieldRef):
				var owner = ownerRef.get();
				if (owner.pack.length == 0 && owner.name == "Type" && fieldRef.get().name == "resolveClass")
					rejectComputedReflection('`Type.resolveClass` used as a function value can find any class', pos);
				else if (isUnserializerClass(owner))
					rejectComputedReflection('`haxe.Unserializer` creates class instances from names in its input', pos);
			case _:
		}
	}

	/**
		Constant-name `Reflect.field(obj, "pos")` (and `setField`, `getProperty`, `setProperty`) on a
		value whose static type declares `pos` is lowered to a typed field read or write that crosses
		Dynamic. The value passed to `Reflect` is an ordinary class or anonymous object, so the other use
		rules do not see the field; this rejects the candidates its declared type names.
	**/
	function checkReflectedField(operation:String, args:Array<TypedExpr>, pos:Position):Void {
		if (args.length < 2 || ["field", "setField", "getProperty", "setProperty"].indexOf(operation) < 0)
			return;
		var name = constantString(args[1]);
		if (name == null)
			return;
		var fields:Array<ClassField> = switch (TypeTools.follow(args[0].t)) {
			case TInst(classRef, _):
				var reflected = classRef.get();
				noteMemberListRead(reflected);
				instanceFieldsWithInherited(reflected);
			case TAnonymous(anonRef): anonRef.get().fields;
			case _: [];
		};
		for (field in fields)
			if (field.name == name)
				use('`Reflect.$operation` with the constant name "$name" stores the field value as Dynamic', pos, [field.type]); // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
	}

	static function instanceFieldsWithInherited(classType:Null<ClassType>):Array<ClassField> {
		var out:Array<ClassField> = [];
		var current = classType;
		while (current != null) {
			out = out.concat(current.fields.get());
			current = current.superClass == null ? null : current.superClass.t.get();
		}
		return out;
	}

	function rejectComputedReflection(message:String, pos:Position):Void {
		inference.rejectAllOpen(InferenceComputedReflectionName, message, pos);
	}

	static function isUnserializerClass(classType:Null<ClassType>):Bool {
		return classType != null && classType.name == "Unserializer" && classType.pack.join(".") == "haxe";
	}

	/** The value of a constant String expression (through parentheses, metadata, and no-op casts), or null. **/
	static function constantString(e:TypedExpr):Null<String> {
		return switch (e.expr) {
			case TConst(TString(value)): value;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): constantString(inner);
			case _: null;
		};
	}

	/**
		`A[I] = value` on an `Array` whose elements hold an inference candidate (inference mode only).

		Why
		- Haxe lets an index write land past the end of an array and fills the gap with `null`. A struct
		  element has no null value, so the struct lowering throws there instead; the program output would
		  change. Explicit `@:rustStruct` documents that difference; an inferred class must not have it.

		What
		- Rejects the candidates in the element type, except for two writes that cannot land past the end:
		  a read-modify-write whose value reads `A[I]` unconditionally first (the read already fails out of
		  range in both lowerings), and an append `A[A.length] = value`. Both need `A` to be a local and the
		  index a constant or a local that the function never reassigns.
		- Those two writes stay safe only while no array holding the class can shrink between the read of
		  the length or element and the write (through another name). They are recorded here and
		  `rejectShrinkableIndexedWrites` rejects their classes when any `pop`, `shift`, or `splice` runs on
		  an array holding them. Writes into a field array (`this.items[i] = v`) are rejected.
	**/
	function checkIndexedWrite(target:TypedExpr, value:TypedExpr, pos:Position):Void {
		var array:TypedExpr;
		var index:TypedExpr;
		switch (unwrap(target).expr) {
			case TArray(a, i):
				array = a;
				index = i;
			case _:
				return;
		}
		var element = arrayElementType(array.t);
		if (element == null || !mentions(element))
			return;
		var arrayLocal = switch (unwrap(array).expr) {
			case TLocal(v) if (!isReassignedLocal(v)): v;
			case _: null;
		};
		if (arrayLocal != null && (isAppendIndex(index, arrayLocal) || isStableIndex(index) && readsElementFirst(value, arrayLocal, index))) {
			var classes:Array<ClassType> = [];
			forEachClassIn(element, classType -> if (inference.isOpen(classType)) classes.push(classType));
			if (classes.length > 0)
				guardedWrites.push({classes: classes, pos: pos});
			return;
		}
		use('a write by index can land past the end of the array, where Haxe fills the gap with `null`, which a struct value does not have',
			pos, [element]);
	}

	/** Index writes accepted while no array holding their classes shrinks; see `checkIndexedWrite`. **/
	var guardedWrites:Array<{classes:Array<ClassType>, pos:Position}> = [];

	/** Class key -> the first `pop`, `shift`, or `splice` on an array holding that class (inference mode). **/
	var shrinkSites:Map<String, Position> = [];

	/** The keys of `shrinkSites`, in the order they were found. **/
	var shrinkOrder:Array<String> = [];

	/** Records that an array holding inference candidates can shrink, when `method` is `pop`, `shift`, or `splice`. **/
	function noteArrayShrink(receiver:TypedExpr, method:String, pos:Position):Void {
		if (inference == null || (method != "pop" && method != "shift" && method != "splice"))
			return;
		var element = arrayElementType(receiver.t);
		if (element == null || !mentions(element))
			return;
		forEachClassIn(element, classType -> {
			var key = RustStructPolicy.classKey(classType);
			if (inference.isCandidate(classType) && !shrinkSites.exists(key)) {
				shrinkSites.set(key, pos);
				shrinkOrder.push(key);
			}
		});
	}

	/** Rejects the classes of guarded index writes when an array holding them can shrink somewhere. **/
	function rejectShrinkableIndexedWrites():Void {
		for (write in guardedWrites)
			for (classType in write.classes) {
				var shrink = shrinkSites.get(RustStructPolicy.classKey(classType));
				if (shrink == null)
					continue;
				var line = haxe.macro.PositionTools.toLocation(shrink).range.start.line;
				inference.reject(classType, InferenceUse,
					"a write by index is safe only while no array of `" + classType.name + '` can shrink, but one is shortened on line $line (`pop`, `shift`, or `splice`)',
					write.pos);
			}
	}

	/** The body whose locals `isReassignedLocal` inspects: the member function or initializer being checked. **/
	var writeScopeBody:Null<TypedExpr> = null;

	var reassignedLocals:Null<Map<Int, Bool>> = null;

	function enterWriteScope(body:Null<TypedExpr>):Void {
		writeScopeBody = body;
		reassignedLocals = null;
	}

	/** Whether the current member body assigns local `v` after its declaration (anywhere, closures included). **/
	function isReassignedLocal(v:TVar):Bool {
		if (reassignedLocals == null) {
			var found:Map<Int, Bool> = [];
			function scan(e:TypedExpr):Void {
				switch (e.expr) {
					case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target):
						switch (unwrap(target).expr) {
							case TLocal(local): found.set(local.id, true);
							case _:
						}
					case _:
				}
				TypedExprTools.iter(e, scan);
			}
			if (writeScopeBody != null)
				scan(writeScopeBody);
			reassignedLocals = found;
		}
		return reassignedLocals.exists(v.id);
	}

	/** An integer constant, or a local the current body never reassigns. **/
	function isStableIndex(index:TypedExpr):Bool {
		return switch (unwrap(index).expr) {
			case TConst(TInt(_)): true;
			case TLocal(v): !isReassignedLocal(v);
			case _: false;
		};
	}

	/** `array.length` on the same local array: the write appends one element. **/
	static function isAppendIndex(index:TypedExpr, arrayLocal:TVar):Bool {
		return switch (unwrap(index).expr) {
			case TField(receiver, FInstance(_, _, fieldRef)) if (fieldRef.get().name == "length"):
				switch (unwrap(receiver).expr) {
					case TLocal(v): v.id == arrayLocal.id;
					case _: false;
				}
			case _: false;
		};
	}

	/**
		Whether evaluating `value` always reads `arrayLocal[index]` (the same constant or local index)
		before it finishes: the read is not inside a branch, loop, `try`, nested function, or the right
		side of `&&`/`||`, and no statement before it in a block can leave early.
	**/
	static function readsElementFirst(value:TypedExpr, arrayLocal:TVar, index:TypedExpr):Bool {
		function sameIndex(other:TypedExpr):Bool {
			return switch ([unwrap(other).expr, unwrap(index).expr]) {
				case [TConst(TInt(a)), TConst(TInt(b))]: a == b;
				case [TLocal(a), TLocal(b)]: a.id == b.id;
				case _: false;
			};
		}
		function reads(e:TypedExpr):Bool {
			switch (e.expr) {
				case TArray(array, other):
					switch (unwrap(array).expr) {
						case TLocal(v) if (v.id == arrayLocal.id && sameIndex(other)): return true;
						case _:
					}
					return reads(array) || reads(other);
				case TIf(condition, _, _):
					return reads(condition);
				case TSwitch(subject, _, _):
					return reads(subject);
				case TBinop(OpBoolAnd | OpBoolOr, left, _):
					return reads(left);
				case TBinop(OpAssign | OpAssignOp(_), _, right):
					return reads(right);
				case TWhile(_, _, _) | TFor(_, _, _) | TFunction(_) | TTry(_, _) | TReturn(_) | TThrow(_) | TBreak | TContinue:
					return false;
				case TBlock(statements):
					for (statement in statements) {
						if (reads(statement))
							return true;
						if (containsExit(statement))
							return false;
					}
					return false;
				case _:
					var found = false;
					TypedExprTools.iter(e, child -> if (!found && reads(child)) found = true);
					return found;
			}
		}
		return reads(value);
	}

	/** Whether `e` contains `return`, `throw`, `break`, or `continue` outside nested functions. **/
	static function containsExit(e:TypedExpr):Bool {
		var found = false;
		function scan(node:TypedExpr):Void {
			if (found)
				return;
			switch (node.expr) {
				case TReturn(_) | TThrow(_) | TBreak | TContinue:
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
		var about = [root.t, target.t];
		switch (root.expr) {
			case TConst(TThis):
			case TLocal(v):
				if (parameterIds.exists(v.id))
					use("`@:rustStruct` parameter `" + v.name + "` cannot be changed: the caller passed a copy, so the change would be lost; copy it into a local first (`var copy = " + v.name + ";`)",
						pos, about);
				else if (loopVariableIds.exists(v.id))
					use("loop variable `" + v.name + "` is a copy of the array element, so changing it would change nothing; index the array instead (`items[i]`)",
						pos, about);
			case TArray(array, _):
				switch (unwrap(array).expr) {
					case TLocal(arrayLocal) if (ownedArrayIds.exists(arrayLocal.id)):
					case _:
						use('only an element of a local array that stays a plain `Vec` can be changed in place (the array must not get a second name, be passed, returned, or captured); copy the element out, change it, and store it back',
							pos, about);
				}
			case TField(_, FStatic(_, _)):
				use('a static `@:rustStruct` field cannot be changed in place in this version; assign a whole new value instead', pos, about);
			case TField(_, _):
				use('a `@:rustStruct` field of a class instance cannot be changed in place in this version; assign a whole new value instead', pos,
					about);
			case _:
				use('this `@:rustStruct` value is a temporary copy, so changing it would change nothing; store it in a local first', pos, about);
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
					index.pos, [target.t, RustStructMutation.placeRoot(target).t]);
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
		// A flow can only break a rule when the argument holds a struct or erases its type (a Dynamic
		// value may become a struct parameter); skip the callee type otherwise.
		var anyRelevant = false;
		for (arg in args)
			if (mentions(arg.t) || isErasedSlot(arg.t)) {
				anyRelevant = true;
				break;
			}
		if (!anyRelevant)
			return;
		switch (TypeTools.follow(functionType)) {
			case TFun(params, _):
				for (i in 0...args.length)
					if (i < params.length && violation == null)
						checkFlow(args[i], params[i].t);
			case _:
				// A call through a Dynamic value (`d.method(v)`) boxes every argument as Dynamic. The
				// explicit check leaves this to representation analysis; inference rejects it here.
				if (inference != null)
					for (arg in args)
						checkFlow(arg, TDynamic(null));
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
		// Every rule below needs a struct on one side; most flows (ordinary values) stop here.
		if (actualStruct == null && expectedStruct == null && !mentions(value.t))
			return;
		var expectedDisplay = TypeTools.toString(TypeTools.follow(expected));
		if (actualStruct != null) {
			if (isNullOfStruct(expected)) {
				use("a `@:rustStruct` value cannot be stored as `Null<" + actualStruct.name + ">`: it has no null value", value.pos, [value.t]);
				return;
			}
			if (expectedStruct != null && classTypeKey(expectedStruct) == classTypeKey(actualStruct))
				return;
			use('a `@:rustStruct` value cannot be stored as `$expectedDisplay`: Dynamic, Any, anonymous, and generic slots need class identity', // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
				value.pos, [value.t, expected]);
			return;
		}
		if (expectedStruct != null && isErasedSlot(value.t)) {
			use("a `" + TypeTools.toString(TypeTools.follow(value.t)) + "` value cannot become a `@:rustStruct` value: the struct type must be known statically",
				value.pos, [expected]);
			return;
		}
		if (mentions(value.t) && isErasedSlot(expected)) {
			use('a value containing a `@:rustStruct` value cannot be stored as `$expectedDisplay`', value.pos, [value.t]);
			return;
		}
		switch ([TypeTools.follow(value.t), TypeTools.follow(expected)]) {
			case [TFun(_, actualReturn), TFun(_, expectedReturn)] if (mentions(actualReturn)
				&& isErasedSlot(expectedReturn)):
				use("a function returning a `@:rustStruct` value cannot be stored as one returning `" + TypeTools.toString(TypeTools.follow(expectedReturn)) + "`",
					value.pos, [actualReturn]);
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
		var localTypes:Map<Int, Type> = [];
		var changedThisInClosure:Null<Position> = null;
		var changedThisType:Null<Type> = null;
		var thisAliases:Map<Int, Bool> = [];
		function recordChange(target:TypedExpr, pos:Position, insideClosure:Bool):Void {
			var root = RustStructMutation.placeRoot(target);
			switch (root.expr) {
				case TLocal(v) if (insideClosure && thisAliases.exists(v.id) && changedThisInClosure == null):
					changedThisInClosure = pos;
					changedThisType = root.t;
				case TLocal(v) if (isStructLocal(v)):
					localTypes.set(v.id, v.t);
					if (!changed.exists(v.id))
						changed.set(v.id, pos);
				case TConst(TThis) if (insideClosure && changedThisInClosure == null):
					changedThisInClosure = pos;
					changedThisType = root.t;
				case _:
			}
		}
		var declaredHere:Map<Int, Bool> = [];
		for (parameter in parameters)
			if (isStructLocal(parameter))
				declaredHere.set(parameter.id, true);
		function scan(e:TypedExpr, insideClosure:Bool):Void {
			switch (e.expr) {
				case TVar(v, init) if (!insideClosure && isStructLocal(v)):
					declaredHere.set(v.id, true);
					if (init != null && unwrap(init).expr.match(TConst(TThis)))
						thisAliases.set(v.id, true);
				case TLocal(v) if (insideClosure && isStructLocal(v)):
					captured.set(v.id, true);
				case TBinop(OpAssign | OpAssignOp(_), target, _):
					switch (unwrap(target).expr) {
						case TLocal(v) if (isStructLocal(v)):
							localTypes.set(v.id, v.t);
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
						case TField(receiver, FInstance(ownerRef, _, fieldRef)) if (RustStructPolicy.isRustStructRef(ownerRef)
							&& mutation.isMutating(ownerRef.get(), fieldRef.get().name)):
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
			if (declaredHere.exists(id) && captured.exists(id)
				&& use('a `@:rustStruct` local captured by a closure cannot be reassigned; copy it into a new local for the closure instead',
					reassigned.get(id), [localTypes.get(id)]))
				return;
		if (changedThisInClosure != null
			&& use('a closure cannot change `this` of a `@:rustStruct` value: the closure holds a copy', changedThisInClosure, [changedThisType]))
			return;
		for (id in changed.keys())
			if (declaredHere.exists(id) && captured.exists(id)
				&& use('a `@:rustStruct` local captured by a closure cannot be changed: the closure holds a copy; copy it into a new local for the closure instead',
					changed.get(id), [localTypes.get(id)]))
				return;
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
					return "cannot have type `Null<" + structClass(inner).name + ">`: a `@:rustStruct` value has no null value";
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
					return inTypeArgument ? "cannot use `" + classType.name + "` as a type argument: only `Array<" + classType.name + ">`"
						+ (metal ? ", `rust.Vec<" + classType.name + ">`," : '') + ' and function types can hold a `@:rustStruct` value in this version' : null;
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

	/**
		Why a struct field of this type is not allowed, or null when it is (Int, Float, Bool, or an acyclic
		struct; inference also allows `isInferredCloneFieldType`).
	**/
	function structFieldTypeError(type:Type, visiting:Map<String, Bool>):Null<String> {
		if (inference != null && isInferredCloneFieldType(type))
			return null;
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
		return "must be Int, Float, Bool, or another `@:rustStruct` class (got `" + TypeTools.toString(type) + "`)";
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
		violate(StructShape, message, pos, null, null);
	}

	/**
		Reports a rejected use of a struct value and returns whether the walk must stop.

		`types` and `classes` name what the use is about: every struct class mentioned in `types`, plus
		`classes`. When checking explicit structs the first violation is kept and the walk stops (true).
		In inference mode the open candidates among them are rejected and the walk goes on (false).
	**/
	function use(message:String, pos:Position, ?types:Array<Type>, ?classes:Array<ClassType>):Bool {
		return violate(StructUse, message, pos, types, classes);
	}

	function violate(kind:RustStructViolationKind, message:String, pos:Position, types:Null<Array<Type>>, classes:Null<Array<ClassType>>):Bool {
		if (inference == null) {
			if (violation == null)
				violation = {kind: kind, message: message, pos: pos};
			return true;
		}
		var subjects = structClassesIn(types, classes);
		if (subjects.length == 0) {
			// A rule fired without naming a struct class. That should not happen; stay safe.
			inference.rejectAllOpen(InferenceUnattributed, message, pos);
			return false;
		}
		for (subject in subjects)
			if (inference.isOpen(subject))
				inference.reject(subject, kind == StructShape ? InferenceShape : InferenceUse, message, pos);
		return false;
	}

	/** The open inference candidates among the struct classes named by `types` and `classes`. **/
	function openCandidatesIn(types:Null<Array<Type>>, classes:Null<Array<ClassType>>):Array<ClassType> {
		var found:Array<ClassType> = [];
		var seen:Map<String, Bool> = [];
		function add(classType:ClassType):Void {
			var key = RustStructPolicy.classKey(classType);
			if (!seen.exists(key) && inference.isOpen(classType)) {
				seen.set(key, true);
				found.push(classType);
			}
		}
		if (classes != null)
			for (classType in classes)
				if (classType != null)
					add(classType);
		if (types != null)
			for (type in types)
				forEachClassIn(type, add);
		return found;
	}

	/**
		The struct classes (explicit or candidate) named by `types` and `classes`. Explicit ones are kept
		so a violation about them counts as attributed; `violate` rejects only the open candidates.
	**/
	function structClassesIn(types:Null<Array<Type>>, classes:Null<Array<ClassType>>):Array<ClassType> {
		var found:Array<ClassType> = [];
		var seen:Map<String, Bool> = [];
		function add(classType:ClassType):Void {
			var key = RustStructPolicy.classKey(classType);
			if (!seen.exists(key) && (RustStructPolicy.isExplicitRustStruct(classType) || inference.isCandidate(classType))) {
				seen.set(key, true);
				found.push(classType);
			}
		}
		if (classes != null)
			for (classType in classes)
				if (classType != null)
					add(classType);
		if (types != null)
			for (type in types)
				forEachClassIn(type, add);
		return found;
	}

	/**
		Calls `visitClass` for every class that `type` names: the type itself, type arguments, function
		arguments and results, anonymous fields, typedef targets, and the underlying type of a user
		abstract (`abstract Pos(Vec2)` names `Vec2`). Recursive typedefs and abstracts are visited once.
	**/
	static function forEachClassIn(type:Null<Type>, visitClass:ClassType->Void):Void {
		var visited:Map<String, Bool> = [];
		function visit(current:Null<Type>):Void {
			if (current == null)
				return;
			switch (current) {
				case TMono(ref):
					visit(ref.get());
				case TLazy(f):
					visit(f());
				case TType(typedefRef, params):
					var typedefType = typedefRef.get();
					for (param in params)
						visit(param);
					var key = "typedef:" + typedefType.module + ":" + typedefType.name;
					if (!visited.exists(key)) {
						visited.set(key, true);
						visit(typedefType.type);
					}
				case TInst(classRef, params):
					var classType = classRef.get();
					if (classType != null)
						visitClass(classType);
					for (param in params)
						visit(param);
				case TAbstract(abstractRef, params):
					for (param in params)
						visit(param);
					var abstractType = abstractRef.get();
					if (abstractType != null && !abstractType.meta.has(":coreType")) {
						var key = "abstract:" + abstractType.module + ":" + abstractType.name;
						if (!visited.exists(key)) {
							visited.set(key, true);
							visit(abstractType.type);
						}
					}
				case TEnum(_, params):
					for (param in params)
						visit(param);
				case TFun(args, ret):
					for (arg in args)
						visit(arg.t);
					visit(ret);
				case TAnonymous(anonRef):
					for (field in anonRef.get().fields)
						visit(field.type);
				case TDynamic(inner):
					if (inner != null)
						visit(inner);
			}
		}
		visit(type);
	}

	static inline function storedFields(classType:ClassType):Array<ClassField> {
		noteMemberListRead(classType);
		return RustStructPolicy.storedFields(classType);
	}

	static inline function isComputedProperty(field:ClassField, read:VarAccess, write:VarAccess):Bool {
		return RustStructPolicy.isComputedProperty(field, read, write);
	}

	/** The `@:rustStruct` class of `type`, looking through typedefs and `Null<T>`, or null. **/
	static function structClass(type:Null<Type>):Null<ClassType> {
		return RustStructPolicy.structClassOf(type);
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
	function isErasedSlot(type:Null<Type>):Bool {
		if (type == null)
			return false;
		return switch (type) {
			case TDynamic(_): true;
			case TAbstract(abstractRef, [inner]) if (abstractRef.toString() == "Null"): isErasedSlot(inner);
			case TAbstract(abstractRef, _): abstractRef.toString() == "Any";
			case TInst(classRef, _):
				// Type parameters are classes of kind KTypeParameter; remember the answer per type path so each
				// class is built once.
				var path = classRef.toString();
				var known = typeParameterPaths.get(path);
				if (known == null) {
					known = classRef.get().kind.match(KTypeParameter(_));
					typeParameterPaths.set(path, known);
				}
				known;
			case TMono(ref): isErasedSlot(ref.get());
			case TLazy(f): isErasedSlot(f());
			case TType(_, _): isErasedSlot(TypeTools.follow(type, true));
			case _: false;
		};
	}

	/** Class type path -> whether it is a type parameter; see `isErasedSlot`. **/
	final typeParameterPaths:Map<String, Bool> = [];

	/** Whether `type` is a function type after typedefs and monomorphs, without a `Context.follow` round trip. **/
	static function isFunctionType(type:Null<Type>):Bool {
		if (type == null)
			return false;
		return switch (type) {
			case TFun(_, _): true;
			case TMono(ref): isFunctionType(ref.get());
			case TLazy(f): isFunctionType(f());
			case TType(_, _): isFunctionType(TypeTools.follow(type, true));
			case TAbstract(abstractRef, [inner]) if (abstractRef.toString() == "Null"): isFunctionType(inner);
			case _: false;
		};
	}

	static function isAbstractOverStruct(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(abstractRef, _): RustStructPolicy.isRustStructType(abstractRef.get().type);
			case _: false;
		};
	}

	function anyArgumentMentionsStruct(args:Array<TypedExpr>):Bool {
		for (arg in args)
			if (mentions(arg.t))
				return true;
		return false;
	}

	/**
		Whether `type` mentions a struct class, as `RustStructPolicy.mentionsStructValue` answers, with
		typedef bodies cached per declaration.

		Why / What / How
		- The body walk asks this for almost every expression, call argument, and local. Following the
		  same large typedefs (records, iterator shapes) again each time made the walk a noticeable part of
		  compile time on large programs (haxe_rust-bvhj).
		- A typedef body is checked once with its own type parameters left open; the type arguments at
		  each use are checked separately, so the answer is the same. `clearMentionCache` runs whenever the
		  struct set changes.
	**/
	function mentions(type:Null<Type>):Bool {
		if (type == null)
			return false;
		return switch (type) {
			case TMono(ref): mentions(ref.get());
			case TLazy(f): mentions(f());
			case TType(typedefRef, params):
				var found = false;
				for (param in params)
					if (mentions(param)) {
						found = true;
						break;
					}
				if (found) true else {
					var typedefType = typedefRef.get();
					var key = typedefType.module + ":" + typedefType.name;
					var cached = typedefMentions.get(key);
					if (cached != null) cached else {
						// A recursive typedef sees `false` for itself while its body is checked.
						typedefMentions.set(key, false);
						var bodyMentions = mentions(typedefType.type);
						typedefMentions.set(key, bodyMentions);
						bodyMentions;
					}
				}
			case TInst(classRef, params):
				if (RustStructPolicy.isRustStructRef(classRef)) true else {
					var found = false;
					for (param in params)
						if (mentions(param)) {
							found = true;
							break;
						}
					found;
				}
			case TAbstract(_, params) | TEnum(_, params):
				var found = false;
				for (param in params)
					if (mentions(param)) {
						found = true;
						break;
					}
				found;
			case TFun(args, ret):
				var found = mentions(ret);
				if (!found)
					for (arg in args)
						if (mentions(arg.t)) {
							found = true;
							break;
						}
				found;
			case TAnonymous(anonRef):
				var found = false;
				for (field in anonRef.get().fields)
					if (mentions(field.type)) {
						found = true;
						break;
					}
				found;
			case _: false;
		};
	}

	/** Typedef declaration key -> whether its body mentions a struct class; see `mentions`. **/
	var typedefMentions:Map<String, Bool> = [];

	/** Local variable id -> whether it holds a struct value; locals are read many times per function. **/
	var structLocals:Map<Int, Bool> = [];

	function clearMentionCache():Void {
		typedefMentions = [];
		structLocals = [];
	}

	/** Whether local `v` holds a struct value (`RustStructPolicy.isRustStructType(v.t)`), cached by id. **/
	function isStructLocal(v:TVar):Bool {
		var known = structLocals.get(v.id);
		if (known == null) {
			known = mentions(v.t) && RustStructPolicy.isRustStructType(v.t);
			structLocals.set(v.id, known);
		}
		return known;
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
		noteMemberListRead(classType);
		for (field in classType.fields.get())
			if (field.name == "toString" && field.kind.match(FMethod(_)))
				switch (TypeTools.follow(field.type)) {
					case TFun([], ret) if (isStringType(ret)):
						return true;
					case _:
				}
		return false;
	}

	/** The class that declares the instance field read by `e`, or null. **/
	static function fieldOwner(e:TypedExpr):Null<ClassType> {
		return switch (unwrap(e).expr) {
			case TField(_, FInstance(ownerRef, _, _)): ownerRef.get();
			case _: null;
		};
	}

	static function isStructFieldAccess(e:TypedExpr):Bool {
		return switch (unwrap(e).expr) {
			case TField(_, FInstance(ownerRef, _, _)): RustStructPolicy.isRustStructRef(ownerRef);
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

	static function isStringType(type:Null<Type>):Bool {
		if (type == null)
			return false;
		return switch (type) {
			case TInst(classRef, []): classRef.toString() == "String";
			case TMono(ref): isStringType(ref.get());
			case TLazy(f): isStringType(f());
			case TType(_, _): isStringType(TypeTools.follow(type, true));
			case TAbstract(abstractRef, [inner]) if (abstractRef.toString() == "Null"): isStringType(inner);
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
