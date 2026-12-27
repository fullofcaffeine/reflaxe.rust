package reflaxe.rust.analyze;

import haxe.ds.ObjectMap;
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.helpers.TypeHelper;
import reflaxe.rust.RustDiagnostic;
import reflaxe.rust.RustDiagnostic.RustDiagnosticId;
import reflaxe.rust.RustSourcePosition;
import reflaxe.rust.facts.ClassShape;
import reflaxe.rust.facts.FactReadLog;
import reflaxe.rust.incremental.AnalysisCache;
import reflaxe.rust.incremental.StartupCache;
import reflaxe.rust.incremental.StartupCache.StartupCaches;
import reflaxe.rust.analyze.GenericNeedAnalyzer.GenericNeed;
import reflaxe.rust.analyze.LocalArrayOwnershipAnalyzer;
import reflaxe.rust.analyze.RepresentationPlan.RustBoundaryKind;
import reflaxe.rust.analyze.RepresentationPlan.RustDecisionOrigin;
import reflaxe.rust.analyze.RepresentationPlan.RustEscapeFact;
import reflaxe.rust.analyze.RepresentationPlan.RustIdentityFact;
import reflaxe.rust.analyze.RepresentationPlan.RustMutationFact;
import reflaxe.rust.analyze.RepresentationPlan.RustNullabilityFact;
import reflaxe.rust.analyze.RepresentationPlan.RustRepresentationFacts;
import reflaxe.rust.analyze.RepresentationPlan.RustRepresentationPlanner;
import reflaxe.rust.analyze.RepresentationPlan.RustSurfaceFact;
import reflaxe.rust.analyze.RepresentationPlan.RustRepresentationDecision;
import reflaxe.rust.analyze.RepresentationPlan.RustRuntimeRequirementKind;
import reflaxe.rust.analyze.RepresentationPlan.RustSourceValueKind;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustRepresentationAnalysisSnapshot;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustRuntimeRequirementCoverage;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustSavedRepresentationCrossing;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustSavedOwnedLocalArray;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustSavedValueStruct;
import reflaxe.rust.analyze.RepresentationUnitSummary.RepresentationMergeStats;

using reflaxe.helpers.ClassFieldHelper;

/**
	Collects representation decisions from user-authored typed AST.

	Why
	- Runtime and no-hxrt analysis used to recognize arrays, dynamic values, and anonymous objects with
	  their own switches, independently from type lowering.
	- A module-path list cannot explain value-level identity, reuse, nullability, or the source span that
	  caused a runtime requirement.

	What
	- Visits executable field bodies plus declared value/parameter/return and enum-payload types, then asks
	  `RepresentationTypeAnalyzer` for every modeled family.
	- Adds one syntax-refined anonymous-object decision when Haxe has already coerced the literal's
	  result type to `Dynamic`.

	How
	- Field-root `TFunction` nodes describe methods, not first-class function values, so only their
	  parameters, result, and body are visited. Nested `TFunction` nodes remain real function values.
	- Origins retain exact byte offsets while absolute classpath filenames become stable logical paths.
	- Results are de-duplicated and sorted by the planner's canonical key.
**/
class RepresentationDecisionAnalyzer {
	public static function collect(moduleTypes:Array<ModuleType>, nullableStringCompat:Bool,
			?classHasSubclasses:ClassType->Bool):Array<RustRepresentationDecision> {
		return collectSnapshot(moduleTypes, nullableStringCompat, classHasSubclasses).decisions();
	}

	/**
		Collects the complete early representation snapshot consumed by later compiler phases.

		Why / What / How
		- Haxe still has complete method bodies at the after-typing callback, while Reflaxe may consume or
		  rewrite those bodies before Rust lowering and no-runtime checks run.
		- Save three small immutable views: user-facing representation decisions, exact Dynamic-boxing
		  actions, and narrowly scoped module-coverage facts.
		- Sort and defensively copy the result so reports, lowering, and no-runtime checks all start from the
		  same deterministic answer without retaining the full typed expression graph.
		- `inferredValueStructs` are the classes that value-struct inference accepted (haxe_rust-bvhj). Each
		  one is saved with its declaration site and the planner's Copy-value decision.
		- `onInferredStructCrossing` receives a Dynamic crossing of a value whose struct classes are all
		  inferred (none has `@:rustStruct`). Inference should have rejected such a class; instead of a
		  build error the caller rejects those classes and runs this analysis again. Without the callback,
		  or when an explicit struct is involved, the crossing stays a build error.
		- `isReported` answers false for a framework class that is only analyzed for its bounds and crossings
		  (`@:rustInferBounds`). Its decisions stay out of the reports about the user's program.
	**/
	public static function collectSnapshot(moduleTypes:Array<ModuleType>, nullableStringCompat:Bool,
			?classHasSubclasses:ClassType->Bool, ?inferredValueStructs:Array<ClassType>,
			?onInferredStructCrossing:(classes:Array<ClassType>, pos:haxe.macro.Expr.Position) -> Void,
			?isKept:ClassType->Bool, ?isReported:ClassType->Bool):RustRepresentationAnalysisSnapshot {
		if (moduleTypes == null)
			return RustRepresentationAnalysisSnapshot.of([], [], []);
		var valueStructs = savedValueStructs(inferredValueStructs);
		var check = Context.defined("reflaxe_rust_representation_split_check");
		var stats:RepresentationMergeStats = {units: 0, sharedDefinitions: 0, comparedCopies: 0, renumberedCrossings: 0,
			skippedAnchoredCrossings: 0, summedArrayCounts: 0, skippedArrayBodies: 0};
		// A later pass of the inference loop records the analysis units again (`FactReadLog.dropUnits`).
		FactReadLog.dropUnits("analysis:");
		var forced = forcedLateRejection(inferredValueStructs);
		var summaries = collectUnitSummaries(moduleTypes, nullableStringCompat, classHasSubclasses, onInferredStructCrossing, true, forced,
			isKept, isReported);
		reflaxe.rust.CompilePhaseTimes.mark("    representation analysis: units");
		var snapshot = RepresentationUnitSummary.merge(summaries, valueStructs, check ? stats : null);
		reflaxe.rust.CompilePhaseTimes.mark("    representation analysis: merge");
		var withSaved = AnalysisCache.substituteHeld(summaries);
		if (withSaved != null) {
			var fresh = RepresentationUnitSummary.describeSnapshot(snapshot);
			var reused = RepresentationUnitSummary.describeSnapshot(RepresentationUnitSummary.merge(withSaved, valueStructs));
			if (fresh != reused) {
				StartupCaches.forget();
				Context.error("internal compiler error: the representation snapshot merged from saved summaries differs from fresh scans "
					+ "(-D reflaxe_rust_incremental_check): " + RepresentationUnitSummary.firstDifferentLine(fresh, reused), Context.currentPos());
			}
		}
		if (check) {
			// The reference scan opens no read-log unit, so it records no reads.
			var reference = RepresentationUnitSummary.merge(collectUnitSummaries(moduleTypes, nullableStringCompat, classHasSubclasses,
				onInferredStructCrossing, false, forced, null, isReported), valueStructs);
			var expected = RepresentationUnitSummary.describeSnapshot(reference);
			var actual = RepresentationUnitSummary.describeSnapshot(snapshot);
			if (expected != actual)
				throw "Representation analysis per unit differs from one shared scan (-D reflaxe_rust_representation_split_check): "
					+ RepresentationUnitSummary.firstDifferentLine(expected, actual);
			Sys.println("[representation-split-check] identical: " + stats.units + " units, " + stats.sharedDefinitions + " shared definitions, "
				+ stats.comparedCopies + " copies compared, " + stats.renumberedCrossings + " crossings renumbered, " + stats.skippedAnchoredCrossings
				+ " anchored crossings kept once, " + stats.summedArrayCounts + " array counts summed, " + stats.skippedArrayBodies
				+ " array bodies kept once");
		}
		return snapshot;
	}

	/**
		The inferred value structs with their declaration sites and planner decisions (haxe_rust-bvhj).
	**/
	static function savedValueStructs(inferredValueStructs:Null<Array<ClassType>>):Array<RustSavedValueStruct> {
		var saved:Array<RustSavedValueStruct> = [];
		if (inferredValueStructs == null)
			return saved;
		for (classType in inferredValueStructs) {
			var modulePath = moduleName(classType.module, classType.pack, classType.name);
			var origin = originAt(modulePath, classType.pos);
			if (origin == null)
				throw "An inferred value struct needs a source origin: " + typePath(classType.pack, classType.name);
			var classKey = RustStructPolicy.classKey(classType);
			var kind = RustStructPolicy.isCloneStruct(classType) ? RustSourceValueKind.SourceCloneValueStruct : RustSourceValueKind.SourceValueStruct;
			var facts = RustRepresentationFacts.of("inferred-value-struct:" + classKey, kind, RustIdentityFact.IdentityNone,
				RustMutationFact.MutationImmutable, RustEscapeFact.EscapeMay, RustSurfaceFact.SurfacePortableHaxe, RustNullabilityFact.NonNullable,
				RustBoundaryKind.BoundaryLocal, origin);
			saved.push(RustSavedValueStruct.of(classKey, typePath(classType.pack, classType.name), origin, RustRepresentationPlanner.decide(facts)));
		}
		return saved;
	}

	/**
		Scans every class, abstract implementation, and enum of the program (incremental generation step 9a).

		Why / What / How
		- With `splitUnits`, each unit scans into a `RepresentationUnitSummary` of its own: its decisions,
		  crossings with action numbers counted from 0, coverage, owned-array candidates, and one summary
		  per shared definition (default argument, constructor default, read-only static constant) it
		  reaches. All per-scan state (seen definitions, expression-keyed maps) starts empty for each unit,
		  so a unit's summary depends only on its own code and the answers it reads, and a later step can
		  keep it between compile-server requests. `RepresentationUnitSummary.merge` combines them.
		- Without `splitUnits` the whole program scans into one summary with shared state, as before step
		  9a. That is the reference `-D reflaxe_rust_representation_split_check` compares against.
	**/
	static function collectUnitSummaries(moduleTypes:Array<ModuleType>, nullableStringCompat:Bool, classHasSubclasses:Null<ClassType->Bool>,
			onInferredStructCrossing:Null<(classes:Array<ClassType>, pos:haxe.macro.Expr.Position) -> Void>, splitUnits:Bool,
			forcedRejection:Null<String>, isKept:Null<ClassType->Bool>, isReported:Null<ClassType->Bool>):Array<RepresentationUnitSummary> {
		var unitSummary = new RepresentationUnitSummary("program");
		var summaries:Array<RepresentationUnitSummary> = splitUnits ? [] : [unitSummary];
		// The summary findings go to: the unit's, or the shared definition being analyzed.
		var current = unitSummary;
		var crossingByExpression:ObjectMap<{}, RustSavedRepresentationCrossing> = new ObjectMap();
		var seenReplayDefinitions:Map<String, Bool> = [];
		var contextualFunctionReturnByExpression:ObjectMap<{}, Type> = new ObjectMap();
		var currentReplayFamily:Null<TypedExprReplayFamily> = null;
		var ownedArrayBodiesCollected:Map<String, Bool> = [];

		// Step 9c (`AnalysisCache`): the read-log unit of the unit being scanned, its declaration, whether its
		// scan raised a late struct rejection, and the saved summary used instead of a scan.
		var unitName:Null<String> = null;
		var unitType:Null<BaseType> = null;
		var unitRejected = false;
		var unitReused:Null<SavedStartupUnit<RepresentationUnitSummary>> = null;
		var unitStarted = 0.0;
		if (onInferredStructCrossing != null) {
			var report = onInferredStructCrossing;
			onInferredStructCrossing = (classes, pos) -> {
				unitRejected = true;
				report(classes, pos);
			};
		}

		function finishUnit():Void {
			if (unitName == null)
				return;
			if (unitReused != null)
				AnalysisCache.cache.stage(unitName, unitType, unitReused.summary, unitReused.reads, false);
			else
				AnalysisCache.cache.stage(unitName, unitType, unitSummary, FactReadLog.unitReadsCopy(unitName), unitRejected);
			FactReadLog.endUnit();
			reflaxe.rust.CompilePhaseTimes.add(unitReused != null ? "representation unit (reused)" : "representation unit (scanned)", unitStarted);
			unitName = null;
		}

		/**
			Starts one unit: its own summary and per-scan state, and its read-log unit `analysis:<key>`, for
			example `analysis:class:pack.Module|pack.Name` (the module keeps two private classes apart).
			Returns false when a saved summary is used instead of a scan.
		**/
		function beginUnit(key:String, type:BaseType, neverReuse:Bool):Bool {
			if (!splitUnits)
				return true;
			finishUnit();
			unitStarted = reflaxe.rust.CompilePhaseTimes.start();
			unitName = AnalysisCache.cache.unitName(key);
			unitType = type;
			unitRejected = false;
			unitReused = AnalysisCache.cache.lookup(unitName, type, neverReuse);
			FactReadLog.beginUnit(AnalysisCache.cache.name, key);
			if (unitReused != null) {
				FactReadLog.adopt(unitReused.reads);
				summaries.push(unitReused.summary);
				return false;
			}
			unitSummary = new RepresentationUnitSummary(key);
			current = unitSummary;
			summaries.push(unitSummary);
			crossingByExpression = new ObjectMap();
			seenReplayDefinitions = [];
			contextualFunctionReturnByExpression = new ObjectMap();
			ownedArrayBodiesCollected = [];
			return true;
		}


		function replayFamilyId(family:Null<TypedExprReplayFamily>):String {
			return family == null ? "" : family.id;
		}

		function withReplayFamily(family:TypedExprReplayFamily, build:() -> Void):Void {
			if (family == null)
				throw "Repeated source analysis requires a typed source definition identity";
			var previous = currentReplayFamily;
			currentReplayFamily = family;
			build();
			currentReplayFamily = previous;
		}

		// Whether the class being scanned belongs in the reports.
		var reported = true;

		function addCoverage(value:RustRuntimeRequirementCoverage):Void {
			if (reported)
				current.addCoverage(value);
		}

		function addDecision(decision:Null<RustRepresentationDecision>):Void {
			if (reported)
				current.addDecision(decision);
		}

		// Mutating `@:rustStruct` method calls on an element change an owned array (haxe_rust-pfb4).
		var structMutation = new RustStructMutation();

		function collectOwnedLocalArrays(modulePath:String, bodyKey:String, body:TypedExpr):Void {
			if (current != unitSummary)
				throw "Representation analysis collected owned arrays inside a shared definition";
			var arrayBody = current.beginArrayBody(bodyKey);
			var result = LocalArrayOwnershipAnalyzer.analyze(body, structMutation);
			var keyById:Map<Int, String> = [];
			var originById:Map<Int, RustDecisionOrigin> = [];
			for (declaration in result.declarations) {
				var origin = originAt(modulePath, declaration.expr.pos);
				if (origin == null)
					continue;
				var key = RustSavedOwnedLocalArray.keyFor(origin, declaration.local.name);
				arrayBody.declarationCounts.set(key, (arrayBody.declarationCounts.exists(key) ? arrayBody.declarationCounts.get(key) : 0) + 1);
				keyById.set(declaration.local.id, key);
				originById.set(declaration.local.id, origin);
			}
			for (declaration in result.declarations) {
				var id = declaration.local.id;
				if (!result.owned.exists(id) || !keyById.exists(id))
					continue;
				// A comprehension temporary is grouped under the local it moves into.
				var groupId = result.movedInto.exists(id) ? result.movedInto.get(id) : id;
				var group = keyById.exists(groupId) ? keyById.get(groupId) : keyById.get(id);
				arrayBody.candidates.push({
					key: keyById.get(id),
					origin: originById.get(id),
					name: declaration.local.name,
					mutated: result.mutated.exists(id),
					movedOut: result.movedOut.exists(id),
					group: group
				});
			}
		}

		function addType(modulePath:String, label:String, type:Type, pos:haxe.macro.Expr.Position):Void {
			if (type == null || pos == null)
				return;
			var origin = originAt(modulePath, pos);
			if (origin == null)
				return;
			var info = Context.getPosInfos(pos);
			var seenTypes:Map<String, Bool> = [];
			var activeDefinitions:Map<String, String> = [];
			var traversalIdentity = RepresentationTypeAnalyzer.traversalIdentityFactory();
			function visitType(current:Type, currentLabel:String):Void {
				if (current == null)
					return;
				var definition:Null<String> = switch (current) {
					case TType(typeRef, _):
						var typedefName = reflaxe.rust.DeclarationPaths.ofTypedef(typeRef);
						typedefName == null ? null : "typedef:" + typedefName.module + ":" + typedefName.packPath + ":" + typedefName.name;
					case TAnonymous(_): "anonymous:" + traversalIdentity(current);
					case TLazy(_): "lazy:" + traversalIdentity(current);
					case _: null;
				};
				var typeKey = traversalIdentity(current);
				var previousTypeKey = definition == null ? null : activeDefinitions.get(definition);
				// `Map<String, Map<String, Int>>` names `Map` again inside its own arguments; that is finite.
				if (previousTypeKey != null && (previousTypeKey == typeKey || TypeNesting.refersToItselfDifferently(current))) {
					if (previousTypeKey != typeKey)
						RustDiagnostic.error(RustDiagnosticId.BorrowRegion,
							"Rust representation cannot safely lower this parameter-changing recursive type. Use a finite owned type instead.", pos);
					return;
				}
				if (seenTypes.exists(typeKey))
					return;
				seenTypes.set(typeKey, true);
				if (definition != null)
					activeDefinitions.set(definition, typeKey);
				var subject = modulePath + "#" + currentLabel + "@" + info.min + ":" + info.max;
				addDecision(RepresentationTypeAnalyzer.tryDecide(subject, current, pos, origin, nullableStringCompat, null, classHasSubclasses));
				var children = directTypeChildren(current);
				for (index in 0...children.length)
					visitType(children[index], currentLabel + "-type-" + index);
				if (previousTypeKey != null)
					activeDefinitions.set(definition, previousTypeKey);
				else if (definition != null)
					activeDefinitions.remove(definition);
			}
			visitType(type, label);
		}

		function rejectAnonymousBorrowedShape(type:Type, value:TypedExpr):Bool {
			var field = RepresentationTypeAnalyzer.anonymousBorrowedField(type);
			if (field == null)
				return false;
			var reason = RepresentationTypeAnalyzer.anonymousBorrowedFieldRejectionReason(field.type);
			if (reason == null)
				return false;
			RustDiagnostic.error(RustDiagnosticId.BorrowRegion,
				'Rust borrow region violation: anonymous field `${field.name}` makes this runtime record shape unsafe. $reason', value.pos);
			return true;
		}

		/**
			Rejects a `@:rustStruct` value (or a value containing one) entering Dynamic storage.

			Why / What / How
			- A struct value is copied wherever it goes; inside Dynamic storage each copy would become a
			  separate runtime object, so identity (`==`, maps keyed by the value) would differ from Haxe.
			- Every real Dynamic crossing is recorded through this analyzer (ordinary expression sites branch
			  by branch, and compiler intrinsics such as constant-name `Reflect.field`), so this is the
			  authoritative rejection; RustStructValidator only adds friendlier messages earlier.
		**/
		function rejectStructDynamicCrossing(actualType:Type, expected:Type, pos:haxe.macro.Expr.Position):Bool {
			if (RepresentationTypeAnalyzer.classify(expected, nullableStringCompat, classHasSubclasses) != RustSourceValueKind.SourceDynamic
				|| !RustStructPolicy.mentionsStructValue(actualType))
				return false;
			if (onInferredStructCrossing != null) {
				var classes = RustStructPolicy.mentionedStructClasses(actualType);
				if (classes.length > 0 && !Lambda.exists(classes, RustStructPolicy.isExplicitRustStruct)) {
					onInferredStructCrossing(classes, pos);
					return true;
				}
			}
			RustDiagnostic.error(RustDiagnosticId.RustStructUse,
				"a `@:rustStruct` value (`" + TypeTools.toString(actualType)
				+ "`) cannot be stored as Dynamic: each copy would become a separate runtime object with its own identity", // dynamic-usage-guard: allow Diagnostic text that names the Dynamic boundary a struct value cannot cross.
				pos);
			return true;
		}

		function isOrdinaryClass(classRef:Ref<ClassType>):Bool {
			var classType = classRef.get();
			return !classType.isExtern && !classType.kind.match(KTypeParameter(_));
		}

		/**
			Saves what a value of an open type needs from its type parameters when it becomes Dynamic.

			Text formatting saves its own needs (`addGenericTextNeeds`), which explicit Rust bounds may decline.
		**/
		function addGenericNeeds(label:String, actualType:Type, expected:Type, pos:haxe.macro.Expr.Position):Void {
			if (StringTools.startsWith(label, "string-")
				|| RepresentationTypeAnalyzer.classify(expected, nullableStringCompat, classHasSubclasses) != RustSourceValueKind.SourceDynamic
				|| RepresentationTypeAnalyzer.classify(actualType, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic)
				return;
			for (classType in RustStructPolicy.mentionedClasses(actualType, isOrdinaryClass))
				current.addObjectTarget(RepresentationTypeAnalyzer.UNTYPED_OBJECT + RustStructPolicy.classKey(classType));
			if (!RepresentationTypeAnalyzer.containsTypeParameter(actualType))
				return;
			var seeds = GenericNeedAnalyzer.seedsOf(actualType, pos);
			if (seeds.length == 0)
				return;
			for (seed in seeds)
				current.genericNeedSeeds.push(seed);
			addCoverage(RustRuntimeRequirementCoverage.family(RustRuntimeRequirementKind.RuntimeDynamic, "hxrt.dynamic"));
		}

		/**
			Stops at `function last<T>(items:Array<T>)` inside a function (haxe_rust-pc67).

			It lowers to a Rust closure, which has one type for all calls and cannot name `T`.
		**/
		function rejectLocalGenericFunction(variable:TVar, pos:haxe.macro.Expr.Position):Void {
			var parameters = variable.extra == null ? null : variable.extra.params;
			if (parameters == null || parameters.length == 0 || !RepresentationTypeAnalyzer.containsTypeParameter(variable.t))
				return;
			RustDiagnostic.error(RustDiagnosticId.LocalGenericFunction,
				"the local function `" + variable.name + "<" + [for (parameter in parameters) parameter.name].join(", ")
				+ ">` has type parameters, which Rust does not allow for a function inside a function. Make it a static function of the class, and pass the local variables that it uses as arguments.",
				pos);
		}

		function addNeedSeed(seed:GenericNeedAnalyzer.GenericNeedSeed):Void
			current.genericNeedSeeds.push(seed);

		/** Saves that a value of the open type `type` is read from an untyped value. **/
		function addUntypedReadNeeds(type:Type, pos:haxe.macro.Expr.Position):Void {
			for (seed in GenericNeedAnalyzer.needSeedsOf(type, cast((GenericNeed.Box : Int) | GenericNeed.Write), pos))
				current.genericNeedSeeds.push(seed);
		}

		/** Saves what reading a record field asks of the type parameters in its type (haxe_rust-f94f). **/
		function addRecordReadNeeds(field:ClassField, pos:haxe.macro.Expr.Position):Void {
			// A method of a record is a stored function, except those of a native iterator.
			var isIteratorMethod = (field.name == "hasNext" || field.name == "next") && field.kind.match(FMethod(_));
			if (!isIteratorMethod && RepresentationTypeAnalyzer.containsTypeParameter(field.type))
				for (seed in GenericNeedAnalyzer.recordReadSeedsOf(field.type, pos))
					current.genericNeedSeeds.push(seed);
		}

		/**
			Saves the class or interface that a Dynamic value is converted to (haxe_rust-j36d).

			The object in the value may have been boxed as another of its types. Only its own generated code
			can convert it, and that code covers only the types saved here.
		**/
		function addObjectTarget(actual:Type, expected:Type):Void {
			if (RepresentationTypeAnalyzer.classify(actual, nullableStringCompat, classHasSubclasses) != RustSourceValueKind.SourceDynamic)
				return;
			var target = RepresentationTypeAnalyzer.objectTargetKey(expected);
			if (target != null)
				current.addObjectTarget(target);
		}

		/**
			Saves the fields that a record type reads and writes in an object (haxe_rust-xd1s).

			`var view:{value:Int} = object` is a live view of the object, so the object's class needs generated
			access to these fields by name. An untyped value can hold such an object too.
		**/
		function addRecordView(actual:TypedExpr, expected:Type):Void {
			var record = switch (OpenMapValue.follow(expected)) {
				case TAnonymous(anonymous): anonymous.get();
				case _: return;
			};
			var fields = [for (field in record.fields) if (RepresentationTypeAnalyzer.readsVariable(actual.t, field)) field.name];
			if (fields.length == 0)
				return;
			// A viewed field is read as an untyped value, which must not hold a copied value struct.
			var viewed = TDynamic(null);
			function holdsStruct():Bool
				return Lambda.exists(record.fields, field -> rejectStructDynamicCrossing(field.type, viewed, actual.pos));
			switch (OpenMapValue.follow(actual.t)) {
				case TInst(classRef, _) if (!classRef.get().isExtern && !classRef.get().kind.match(KTypeParameter(_))):
					if (holdsStruct() || rejectStructDynamicCrossing(actual.t, viewed, actual.pos))
						return;
					addGenericNeeds("record-view", actual.t, viewed, actual.pos);
					// The class reads such a field as an untyped value, and converts one back to write it.
					var owner = classRef.get();
					var given = [for (parameter in owner.params) parameter.t];
					while (owner != null) {
						for (field in owner.fields.get())
							if (field.kind.match(FVar(_, _)) && fields.contains(field.name))
								for (seed in GenericNeedAnalyzer.needSeedsOf(TypeTools.applyTypeParameters(field.type, owner.params, given),
									cast((GenericNeed.Box : Int) | GenericNeed.Write), actual.pos))
									current.genericNeedSeeds.push(seed);
						var parent = owner.superClass;
						if (parent != null)
							given = [for (type in parent.params) TypeTools.applyTypeParameters(type, owner.params, given)];
						owner = parent == null ? null : parent.t.get();
					}
				case type if (RepresentationTypeAnalyzer.classify(type, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic):
					if (holdsStruct())
						return;
				case _:
					return;
			}
			for (field in fields)
				current.addObjectTarget(RepresentationTypeAnalyzer.VIEWED_FIELD + field);
		}

		/** Whether both record types have methods, or both have variables: only the first kind is a native iterator. **/
		function sameRecordKind(left:Type, right:Type):Bool {
			function hasMethods(type:Type):Bool
				return switch (OpenMapValue.follow(type)) {
					case TAnonymous(record): Lambda.exists(record.get().fields, field -> field.kind.match(FMethod(_)));
					case _: false;
				};
			return hasMethods(left) == hasMethods(right);
		}

		/**
			Saves what an object asks of its type parameters when a record type takes its methods, as in
			`function lazy<T>(v:T):Iterator<T> return new Repeat(v)`: the record keeps the object in its functions.
		**/
		function addProtocolNeeds(actual:TypedExpr, expected:Type):Void {
			if (!OpenMapValue.follow(expected).match(TAnonymous(_)))
				return;
			switch (OpenMapValue.follow(actual.t)) {
				case TInst(classRef, _) if (!classRef.get().kind.match(KTypeParameter(_))):
					// The runtime's own iterator over an array only copies elements.
					var need = classRef.get().module == "haxe.iterators.ArrayIterator" ? GenericNeed.Clone : GenericNeed.Own;
					for (seed in GenericNeedAnalyzer.needSeedsOf(actual.t, need, actual.pos))
						current.genericNeedSeeds.push(seed);
				case TAnonymous(_):
					// A record that becomes an iterator is kept in the iterator's functions.
					for (seed in GenericNeedAnalyzer.needSeedsOf(expected, GenericNeed.Own, actual.pos))
						if (!sameRecordKind(actual.t, expected))
							current.genericNeedSeeds.push(seed);
				case _:
			}
		}

		var noHxrt = Context.defined("rust_no_hxrt");

		/**
			Saves that a value whose type mentions a type parameter is turned into text (haxe_rust-oala).

			Only the concrete type knows its Haxe text, so `Std.string(v)`, and the concatenation that Haxe
			rewrites to it, converts `v` to Dynamic as an assignment would and formats the result.
			`rust_no_hxrt` has no runtime to do that, so such a value keeps Rust's `Debug` text there.
		**/
		function addGenericTextNeeds(type:Type, pos:haxe.macro.Expr.Position):Bool {
			// A plain record mentions `T` but asks nothing of it: its fields are untyped values already.
			if (noHxrt || !RepresentationTypeAnalyzer.containsTypeParameter(type))
				return false;
			var seeds = GenericNeedAnalyzer.seedsOf(type, pos, true);
			for (seed in seeds)
				current.genericNeedSeeds.push(seed);
			addCoverage(RustRuntimeRequirementCoverage.family(RustRuntimeRequirementKind.RuntimeDynamic, "hxrt.dynamic"));
			return true;
		}

		/** Whether a value of this type is a shared trait object: an interface, or a class with subclasses. **/
		function isTraitObject(type:Type):Bool {
			return switch (TypeTools.follow(type)) {
				case TInst(classRef, _):
					var classType = classRef.get();
					!classType.kind.match(KTypeParameter(_)) && (classType.isInterface || classHasSubclasses != null && classHasSubclasses(classType));
				case _: false;
			};
		}

		/** Saves that an object of an open type becomes a shared trait object, which Rust keeps only without borrowed parts. **/
		function addSharedObjectNeeds(type:Type, pos:haxe.macro.Expr.Position):Void {
			for (seed in GenericNeedAnalyzer.needSeedsOf(type, GenericNeed.Own, pos))
				current.genericNeedSeeds.push(seed);
		}

		/**
			Saves that `var s:Slot<U> = new Slot();` in a generic function needs of `U` what `class Slot<T>` needs of
			`T`. A signature that names `Slot<U>` states it too, but a body can use one that no signature shows.
		**/
		function addHeldObjectNeeds(type:Type, pos:haxe.macro.Expr.Position):Void {
			switch (TypeTools.follow(type)) {
				case TInst(_.get() => classType, arguments) if (arguments.length > 0 && !classType.isExtern && !classType.meta.has(":rustGeneric")
					&& !classType.kind.match(KTypeParameter(_)) && RepresentationTypeAnalyzer.containsTypeParameter(type)):
					addSharedObjectNeeds(type, pos);
				case _:
			}
		}

		/** Saves that `items.iterator()` copies the elements that it gives. **/
		function addCopyNeeds(type:Type, pos:haxe.macro.Expr.Position):Void {
			for (seed in GenericNeedAnalyzer.needSeedsOf(type, GenericNeed.Clone, pos))
				current.genericNeedSeeds.push(seed);
		}

		/**
			Saves what a function value asks of the open types of the values that it keeps.

			`return () -> v;` with `v:T` is a shared trait object that holds `v` (haxe_rust-thyg).
		**/
		function addCapturedValueNeeds(fn:TFunc, pos:haxe.macro.Expr.Position):Void {
			var own:Map<Int, Bool> = [for (argument in fn.args) argument.v.id => true];
			function scan(expression:TypedExpr):Void {
				switch (expression.expr) {
					case TVar(variable, _) | TFor(variable, _, _): own.set(variable.id, true);
					case TFunction(inner):
						for (argument in inner.args)
							own.set(argument.v.id, true);
					case TTry(_, catches):
						for (entry in catches)
							own.set(entry.v.id, true);
					case TLocal(variable) if (!own.exists(variable.id) && RepresentationTypeAnalyzer.containsTypeParameter(variable.t)):
						addSharedObjectNeeds(variable.t, pos);
					case TConst(TThis) if (RepresentationTypeAnalyzer.containsTypeParameter(expression.t)):
						addSharedObjectNeeds(expression.t, pos);
					case _:
				}
				TypedExprTools.iter(expression, scan);
			}
			scan(fn.expr);
		}

		/** Saves that generated code turns a value of `type` into Dynamic, where no source expression does. **/
		function addUntypedCallNeed():Void {
			if (!Lambda.exists(current.genericNeedSeeds, seed -> seed.needs == GenericNeed.Call))
				current.genericNeedSeeds.push(GenericNeedAnalyzer.untypedCallSeed());
		}

		/** Saves that a value of a type parameter is used as its constraint. **/
		function addConstraintNeeds(value:TypedExpr):Void {
			for (seed in GenericNeedAnalyzer.needSeedsOf(GenericNeedAnalyzer.nullContent(value.t), GenericNeed.As, value.pos))
				current.genericNeedSeeds.push(seed);
			// A shared object of type `Ranked<T>` holds nothing borrowed.
			for (constraint in GenericNeedAnalyzer.constraintsOf(GenericNeedAnalyzer.openParameter(GenericNeedAnalyzer.nullContent(value.t))))
				for (seed in GenericNeedAnalyzer.needSeedsOf(constraint, GenericNeed.Own, value.pos))
					current.genericNeedSeeds.push(seed);
		}

		function addBoxNeeds(type:Type, pos:haxe.macro.Expr.Position):Void {
			for (seed in GenericNeedAnalyzer.seedsOf(type, pos))
				current.genericNeedSeeds.push(seed);
		}

		/** Saves that two values whose type mentions a type parameter are compared (haxe_rust-72j8). **/
		function addEqualityNeeds(left:TypedExpr, right:TypedExpr, pos:haxe.macro.Expr.Position):Void {
			for (operand in [left, right])
				for (seed in GenericNeedAnalyzer.nullTestSeedsOf(operand.t, pos))
					current.genericNeedSeeds.push(seed);
			// A test against `null` compares nothing.
			if (isNullConstant(left) || isNullConstant(right)) {
				for (operand in [left, right])
					if (GenericNeedAnalyzer.openParameter(operand.t) != null)
						for (seed in GenericNeedAnalyzer.needSeedsOf(operand.t, GenericNeed.Null, pos))
							current.genericNeedSeeds.push(seed);
				return;
			}
			for (seed in GenericNeedAnalyzer.equalitySeedsOf(left.t, right.t, pos))
				current.genericNeedSeeds.push(seed);
		}

		/** Saves that an `Array` method looks for an element of a type parameter. **/
		function addSearchNeeds(callee:TypedExpr, pos:haxe.macro.Expr.Position):Void {
			switch (unwrapMetaParen(callee).expr) {
				case TField(array, FInstance(_, _, fieldRef)) if (["contains", "remove", "indexOf", "lastIndexOf"].contains(fieldRef.get().name)):
					var element = GenericNeedAnalyzer.arrayElement(array.t);
					if (element != null)
						for (seed in GenericNeedAnalyzer.needSeedsOf(element, GenericNeed.Eq, pos))
							current.genericNeedSeeds.push(seed);
				case _:
			}
		}

		/** The locals that some earlier statement sets to `null`, by id. **/
		var nullLocals:Map<Int, Bool> = [];

		/**
			Whether `value` can be `null`: a branch of it is the constant, or a local that the program sets to `null`
			(`var found = null; ...; return found;`).
		**/
		function holdsNull(value:TypedExpr):Bool
			return Lambda.exists(EnumCaseValues.results(value), result -> switch (result.expr) {
				case TConst(TNull): true;
				case TLocal(local): nullLocals.exists(local.id);
				case _: false;
			});

		/** Records `local = value` for `holdsNull`, which is asked only for values that go to an enum type. **/
		function noteNullLocal(local:TVar, value:TypedExpr):Void
			switch (TypeTools.follow(local.t)) {
				case TEnum(_, _) | TDynamic(_) | TMono(_) if (holdsNull(value)): nullLocals.set(local.id, true);
				case _:
			}

		/** Saves that a value of `type` holds null, when `type` is a bare enum (`EnumNullPolicy`). **/
		function addEnumNull(type:Type):Void {
			switch (openAliases(type)) {
				case TEnum(enumRef, _):
					current.addEnumNullSeed(enumRef.toString());
				case _:
			}
		}

		/**
			Saves that `value == null` asks a bare enum value for null. `var c = cells[i]; c == null` must see the
			missing element. A direct `cells[i] == null` asks the array and needs no null in the enum.
		**/
		function addEnumNullTest(value:TypedExpr, other:TypedExpr):Void
			if (isNullConstant(other) && !unwrapMetaParen(value).expr.match(TArray(_, _)))
				addEnumNull(value.t);

		/** The argument types of an enum case that is built with untyped values, or null for any other case. **/
		function untypedCaseArguments(call:TypedExpr, constructor:EnumField):Null<Array<Type>> {
			if (current.enumCaseSeeds.length == 0)
				return null;
			var untypedCase = current.enumCaseAt(EnumCaseValues.key(call));
			return untypedCase == null ? null : functionArgumentTypes(EnumCaseValues.constructorType(constructor,
				EnumCaseValues.withUntyped(call.t, untypedCase)));
		}

		function addCrossing(modulePath:String, label:String, actual:TypedExpr, expected:Type, ?relatedModulePath:String, ?whole:TypedExpr):Void {
			if (actual == null || expected == null)
				return;
			for (seed in EnumCaseValues.wanted(actual, expected))
				current.addEnumCaseSeed(seed);
			// The elements of a new `Array<T>` become untyped ones.
			var from = GenericNeedAnalyzer.arrayElement(actual.t);
			var to = from == null ? null : GenericNeedAnalyzer.arrayElement(expected);
			if (to != null)
				addGenericNeeds(label, from, to, actual.pos);
			addObjectTarget(actual.t, expected);
			addRecordView(actual, expected);
			addProtocolNeeds(actual, expected);
			if (openAliases(expected).match(TEnum(_, _)) && holdsNull(actual))
				addEnumNull(expected);
			if (GenericNeedAnalyzer.constraintFor(actual.t, expected) != null)
				addConstraintNeeds(actual);
			// `return i < items.length ? items[i] : null;` in a function that returns `T`.
			if (GenericNeedAnalyzer.openParameter(expected) != null
				&& (GenericNeedAnalyzer.nullableParameter(actual.t) != null || Lambda.exists(EnumCaseValues.results(actual), isNullConstant)))
				for (seed in GenericNeedAnalyzer.needSeedsOf(expected, GenericNeed.NullValue, actual.pos))
					current.genericNeedSeeds.push(seed);
			// An untyped value becomes a `T` through `HxBox`; for an `Array<T>` the runtime copies the elements.
			if (GenericNeedAnalyzer.openParameters(expected).length > 0
				&& RepresentationTypeAnalyzer.classify(actual.t, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic) {
				var isParameter = (GenericNeedAnalyzer.nullableParameter(expected) ?? GenericNeedAnalyzer.openParameter(expected)) != null;
				var arrayParameter = GenericNeedAnalyzer.arrayParameter(expected);
				for (seed in GenericNeedAnalyzer.needSeedsOf(expected, isParameter ? GenericNeed.Write : GenericNeed.Own, actual.pos)) {
					if (arrayParameter != null && seed.parameter == GenericNeedAnalyzer.parameterId(arrayParameter))
						seed.needs |= GenericNeed.UntypedArray;
					current.genericNeedSeeds.push(seed);
				}
			}
			// `var f = untyped; f(1)`: Haxe gives `f` a function type.
			if (TypeTools.follow(expected).match(TFun(_, _))
				&& RepresentationTypeAnalyzer.classify(actual.t, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic)
				addUntypedCallNeed();
			switch [TypeTools.follow(actual.t), TypeTools.follow(expected)] {
				case [TFun(given, givenResult), TFun(wanted, wantedResult)] if (given.length == wanted.length):
					// The adapter that lowering puts around the function converts each argument and the result.
					for (index in 0...given.length)
						addGenericNeeds("function-signature", wanted[index].t, given[index].t, actual.pos);
					addGenericNeeds("function-signature", givenResult, wantedResult, actual.pos);
				case _:
			}
			if (isTraitObject(expected))
				addSharedObjectNeeds(actual.t, actual.pos);
			// Validate the destination record while its declared field shape is still available. This covers
			// values decoded from Dynamic into an ordinary abstract around an anonymous record; waiting for a
			// later reflection call would report the mutation rather than the first unsupported materialization.
			if (RepresentationTypeAnalyzer.classify(expected, nullableStringCompat, classHasSubclasses)
				== RustSourceValueKind.SourceAnonymousObject
				&& rejectAnonymousBorrowedShape(expected, actual))
				return;
			var actualCore = unwrapMetaParen(actual);
			switch (actualCore.expr) {
				case TFunction(_):
					switch (TypeTools.follow(expected)) {
						case TFun(_, expectedResult):
							contextualFunctionReturnByExpression.set(actualCore, expectedResult);
						case _:
					}
				case _:
			}
			var origin = originAt(modulePath, actual.pos);
			if (origin == null)
				return;
			var info = Context.getPosInfos(actual.pos);
			var subject = modulePath + "#" + label + "@" + info.min + ":" + info.max;
			var groupDecision = RepresentationTypeAnalyzer.tryDecideExprCrossing(subject, actual, expected, origin, nullableStringCompat, classHasSubclasses);

			function emissionSites(expression:TypedExpr):Array<TypedExpr> {
				// Where lowering converts one arm of a Dynamic-valued switch or `try`, as `RustCompiler.compileSwitchArmExpr`
				// does: a block arm at its final value, which may sit at another position than the block (Haxe
				// gives an arm that binds enum arguments the arm's position, not its value's); a jump arm nowhere;
				// any other arm as a whole (haxe_rust-qx3z).
				function switchArmSites(arm:TypedExpr):Array<TypedExpr> {
					return switch (arm.expr) {
						case TBlock(expressions) if (expressions.length > 0):
							emissionSites(expressions[expressions.length - 1]);
						case TThrow(_) | TReturn(_) | TBreak | TContinue:
							[];
						case _:
							emissionSites(arm);
					};
				}

				var current = unwrapMetaParen(expression);
				if (RepresentationTypeAnalyzer.classify(current.t, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic) {
					return switch (current.expr) {
						case TIf(_, thenExpr, elseExpr) if (elseExpr != null):
							emissionSites(thenExpr).concat(emissionSites(elseExpr));
						case TSwitch(_, cases, defaultExpr):
							var sites:Array<TypedExpr> = [];
							for (entry in cases)
								sites = sites.concat(switchArmSites(entry.expr));
							if (defaultExpr != null)
								sites = sites.concat(switchArmSites(defaultExpr));
							sites;
						case TTry(body, catches):
							var sites = switchArmSites(body);
							for (entry in catches)
								sites = sites.concat(switchArmSites(entry.expr));
							sites;
						case TBlock(expressions) if (expressions.length > 0):
							emissionSites(expressions[expressions.length - 1]);
						case TCast(inner, _):
							emissionSites(inner);
						case _:
							[current];
					};
				}
				// Keep a concrete crossing anchored to its complete source expression. Haxe's later
				// optimizer can replace a parenthesized compound update with an `@:mergeBlock` whose
				// source range matches the wrapper, not the inner update. Dynamic control results remain
				// branch-specific above because lowering creates one runtime value per reachable branch.
				return [expression];
			}

			var addedAction = false;
			for (site in emissionSites(actual)) {
				if (RepresentationTypeAnalyzer.classify(expected, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic
					&& rejectAnonymousBorrowedShape(site.t, site))
					return;
				if (rejectStructDynamicCrossing(site.t, expected, site.pos))
					return;
				var siteOrigin = originAt(modulePath, site.pos);
				if (siteOrigin == null)
					continue;
				var rejection = RepresentationTypeAnalyzer.dynamicCrossingRejectionReason(site.t, expected, nullableStringCompat,
					classHasSubclasses);
				if (rejection != null) {
					RustDiagnostic.error(RustDiagnosticId.BorrowRegion, "Rust borrow region violation: " + rejection, site.pos);
					return;
				}
				var typeCheck = RepresentationTypeAnalyzer.tryDynamicCrossingTypeCheck(site.t, expected, nullableStringCompat, classHasSubclasses);
				var decision = RepresentationTypeAnalyzer.tryDecideCrossing(subject + "-action", site.t, expected, site.pos, siteOrigin,
					nullableStringCompat, classHasSubclasses);
				addGenericNeeds(label, site.t, expected, site.pos);
				if (decision == null || typeCheck == null)
					continue;
				var existing = crossingByExpression.get(site);
				if (existing != null) {
					if (existing.decision.sourceKind != decision.sourceKind
						|| existing.decision.representation != decision.representation
						|| existing.decision.reuse != decision.reuse
						|| existing.typeCheck.canonicalKey() != typeCheck.canonicalKey()
						|| replayFamilyId(existing.replayFamily) != replayFamilyId(currentReplayFamily))
						throw 'Conflicting saved Dynamic crossings at `${existing.baseKey}`'; // dynamic-usage-guard: allow diagnostic text names the saved Dynamic crossing
					continue;
				}
				var baseKey = RustSavedRepresentationCrossing.baseKeyFor(siteOrigin, typeCheck);
				// Haxe gives the `switch` over a call's result the position of that call, so its arms lie outside it.
				var boundary = whole != null && (siteOrigin.startByte < origin.startByte || siteOrigin.endByte > origin.endByte)
					? originAt(modulePath, whole.pos) : origin;
				var saved = RustSavedRepresentationCrossing.of(siteOrigin, decision, typeCheck, current.takeOrdinal(baseKey), boundary, currentReplayFamily);
				crossingByExpression.set(site, saved);
				current.crossings.push(saved);
				addedAction = true;
			}
			if (addedAction) {
				if (groupDecision != null) {
					addDecision(groupDecision);
				} else {
					// Mixed concrete branches cannot share one source representation, but the complete control
					// expression is still one Haxe Dynamic value and should produce one user-facing report row.
					addDecision(RepresentationTypeAnalyzer.tryDecide(subject + "-result", actual.t, actual.pos, origin, nullableStringCompat, null,
						classHasSubclasses));
				}
				addCoverage(RustRuntimeRequirementCoverage.family(RustRuntimeRequirementKind.RuntimeDynamic, "hxrt.dynamic"));
				if (relatedModulePath != null && (relatedModulePath == "haxe.Json" || StringTools.startsWith(relatedModulePath, "haxe.json."))) {
					addCoverage(RustRuntimeRequirementCoverage.exact(RustRuntimeRequirementKind.RuntimeDynamic, "haxe.Json"));
					addCoverage(RustRuntimeRequirementCoverage.family(RustRuntimeRequirementKind.RuntimeDynamic, "haxe.json"));
					addCoverage(RustRuntimeRequirementCoverage.family(RustRuntimeRequirementKind.RuntimeDynamic, "hxrt.json"));
				}
			}
		}

		/**
			Registers a declaration expression only after lowering has a real use that will emit it.

			Why / What / How
			- Defaults and read-only static constants live on their declaration but may be emitted at several
			  call or read sites. An unused declaration must create no saved Dynamic action.
			- Use the private module plus exact source bytes as the definition identity, and analyze the
			  declaration expression once after its first real use is found.
			- Later emitted uses reuse that saved action through the compiler's explicit replay context.
		**/
		function scanReplayedDefinition(owner:ClassType, modulePath:String, family:TypedExprReplayFamily, expression:TypedExpr, build:() -> Void):Void {
			var origin = originAt(modulePath, expression.pos);
			if (origin == null)
				return;
			var key = family.id + "\u0000" + origin.modulePath + "\u0000" + origin.sourceFile + "\u0000" + origin.startByte + "\u0000"
				+ origin.endByte;
			if (seenReplayDefinitions.exists(key))
				return;
			seenReplayDefinitions.set(key, true);
			if (!splitUnits) {
				withReplayFamily(family, build);
				return;
			}
			// Per unit, the definition's findings are a summary of their own, so the merge can take them
			// once whichever unit reaches the definition first.
			var outer = current;
			var outerReported = reported;
			current = new RepresentationUnitSummary(key);
			// Every unit that reaches the definition has to find the same, so its own class decides.
			reported = isReported == null || isReported(owner);
			unitSummary.definitions.push(current);
			withReplayFamily(family, build);
			current = outer;
			reported = outerReported;
		}

		/**
			Saves a compiler-intrinsic result conversion whose concrete type is known from typed metadata.

			Why / What / How
			- A call such as constant-name `Reflect.field` is typed Dynamic as a whole, but lowering can read
			  the selected field using its concrete declaration before it creates the Dynamic result.
			- The ordinary expression crossing helper cannot recover that hidden concrete result type.
			- Anchor one explicit action to the call bytes, assign the next stable action number, and feed the
			  same decision into reports, runtime checks, and later lowering consumption.
		**/
		function addAnchoredCrossing(modulePath:String, label:String, anchor:TypedExpr, actualType:Type, expected:Type):Void {
			if (anchor == null || actualType == null || expected == null)
				return;
			if (rejectStructDynamicCrossing(actualType, expected, anchor.pos))
				return;
			var origin = originAt(modulePath, anchor.pos);
			if (origin == null)
				return;
			var info = Context.getPosInfos(anchor.pos);
			var subject = modulePath + "#" + label + "@" + info.min + ":" + info.max;
			var decision = RepresentationTypeAnalyzer.tryDecideCrossing(subject, actualType, expected, anchor.pos, origin, nullableStringCompat,
				classHasSubclasses);
			var typeCheck = RepresentationTypeAnalyzer.tryDynamicCrossingTypeCheck(actualType, expected, nullableStringCompat, classHasSubclasses);
			addGenericNeeds(label, actualType, expected, anchor.pos);
			if (decision == null || typeCheck == null)
				return;
			var dedupeKey = label + "\u0000" + RustSavedRepresentationCrossing.baseKeyFor(origin, typeCheck);
			if (current.seenAnchoredCrossings.exists(dedupeKey))
				return;
			var baseKey = RustSavedRepresentationCrossing.baseKeyFor(origin, typeCheck);
			current.addAnchoredCrossing(RustSavedRepresentationCrossing.of(origin, decision, typeCheck, current.takeOrdinal(baseKey), origin,
				currentReplayFamily), dedupeKey);
			addDecision(decision);
			addCoverage(RustRuntimeRequirementCoverage.family(RustRuntimeRequirementKind.RuntimeDynamic, "hxrt.dynamic"));
		}

		function isSourceDynamic(type:Type):Bool {
			return RepresentationTypeAnalyzer.classify(type, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic;
		}
		/** Whether `value` is an `if`, `switch`, `try` or block that Haxe types as untyped: each branch is converted. **/
		function isUntypedControlValue(value:TypedExpr):Bool {
			var current = unwrapMetaParen(value);
			return current.expr.match(TIf(_, _, _) | TSwitch(_, _, _) | TTry(_, _) | TBlock(_)) && isSourceDynamic(current.t);
		}


		/** The index of `target` when it is an element of a value that only the running program knows. **/
		function dynamicElementIndex(target:TypedExpr):Null<TypedExpr> {
			return switch (unwrapMetaParen(target).expr) {
				case TArray(array, index) if (isSourceDynamic(array.t)): index;
				case _: null;
			};
		}
		/**
			Saves the boxing of a typed operand of a Dynamic operator (`ds < "t"`, `d + flag`): when one
			operand is Dynamic, the other is boxed unless it is a plain `Int`/`Float` or the `null`
			literal, mirroring `RustCompiler.compileBorrowedDynamicOperand` (haxe_rust-d61q).
		**/
		function addDynamicOperatorCrossings(modulePath:String, label:String, left:TypedExpr, right:TypedExpr):Void {
			var leftDynamic = isSourceDynamic(left.t);
			var rightDynamic = isSourceDynamic(right.t);
			if (!leftDynamic && !rightDynamic)
				return;
			function boxed(operand:TypedExpr, isDynamic:Bool):Bool {
				return !isDynamic && !RepresentationTypeAnalyzer.isPlainNumericType(operand.t) && !unwrapMetaParen(operand).expr.match(TConst(TNull));
			}
			if (boxed(left, leftDynamic))
				addCrossing(modulePath, label + "-left-boundary", left, Context.getType("Dynamic")); // dynamic-usage-guard: allow boxed operand of a Dynamic operator
			if (boxed(right, rightDynamic))
				addCrossing(modulePath, label + "-right-boundary", right, Context.getType("Dynamic")); // dynamic-usage-guard: allow boxed operand of a Dynamic operator
		}
		function isStringFamily(type:Type):Bool {
			return switch (RepresentationTypeAnalyzer.classify(type, nullableStringCompat, classHasSubclasses)) {
				case RustSourceValueKind.SourceString | RustSourceValueKind.SourceNullableStringCompat: true;
				case _: false;
			};
		}

		function rejectAnonymousBorrowedField(fieldName:String, declaredType:Type, value:TypedExpr):Bool {
			var reason = RepresentationTypeAnalyzer.anonymousBorrowedFieldRejectionReason(declaredType);
			if (reason == null)
				return false;
			RustDiagnostic.error(RustDiagnosticId.BorrowRegion,
				'Rust borrow region violation: anonymous field `$fieldName` cannot be stored safely. $reason', value.pos);
			return true;
		}

		function arrayElementType(type:Type):Null<Type> {
			return switch (TypeTools.follow(type)) {
				case TInst(classRef, parameters) if (parameters.length == 1):
					var classType = classRef.get();
					classType != null && classType.pack.length == 0 && classType.name == "Array" ? parameters[0] : null;
				case _:
					null;
			};
		}

		/**
			The value that `return` converts. Haxe types `() -> { step(); value; }` as the return of a whole
			block and later moves the return to the last value, so lowering converts that value.
		**/
		function returnedValue(value:TypedExpr):TypedExpr {
			// Haxe marks the block of a `switch` over a call's result with `@:ast`.
			return switch (unwrapMetaParen(value).expr) {
				case TBlock(expressions) if (expressions.length > 0): returnedValue(expressions[expressions.length - 1]);
				case _: value;
			}
		}

		function addImplicitResultCrossing(modulePath:String, body:TypedExpr, expectedReturn:Type):Void {
			if (body == null || expectedReturn == null || TypeHelper.isVoid(TypeTools.follow(expectedReturn)))
				return;
			var result = unwrapMetaParen(body);
			switch (result.expr) {
				case TBlock(expressions) if (expressions.length > 0):
					var index = 0;
					while (index < expressions.length - 1) {
						if (TypedExprControlFlow.stopsFollowingStatements(expressions[index]))
							return;
						index++;
					}
					result = unwrapMetaParen(expressions[expressions.length - 1]);
				case _:
			}
			switch (result.expr) {
				case TReturn(_) | TThrow(_) | TBreak | TContinue:
				case _:
					addCrossing(modulePath, "implicit-result-boundary", result, expectedReturn);
			}
		}

		function scanExpr(modulePath:String, root:TypedExpr, fieldRoot:Bool):Void {
			function visit(expr:TypedExpr, rootFunction:Bool, suppressCurrent:Bool, forceValuePosition:Bool = false,
					expectedReturn:Null<Type> = null):Void {
				if (expr == null)
					return;
				var current = unwrapMetaParen(expr);
				var functionNode = switch (current.expr) {
					case TFunction(_): true;
					case _: false;
				};
				var valueBearing = switch (current.expr) {
					case TConst(_) | TLocal(_) | TArray(_, _) | TBinop(_, _, _) | TField(_, _) | TArrayDecl(_) | TCall(_, _) | TNew(_, _, _)
						| TUnop(_, _, _) | TFunction(_) | TCast(_, _) | TObjectDecl(_):
						true;
					case _:
						false;
				};
				if (!suppressCurrent && (valueBearing || forceValuePosition) && !(rootFunction && functionNode))
					addType(modulePath, "expr", current.t, current.pos);

				if (current.expr.match(TNew(_, _, _) | TCall(_, _)))
					addHeldObjectNeeds(current.t, current.pos);
				switch (current.expr) {
					// `box.set` as a value keeps `box`.
					case TField(object, FClosure(_, _)) if (RepresentationTypeAnalyzer.containsTypeParameter(object.t)):
						addSharedObjectNeeds(object.t, current.pos);
					case _:
				}
				switch (current.expr) {
					case TCall(callee, arguments) if (isSourceDynamic(callee.t) || TypedCallableTarget.untypedMember(callee) != null):
						addUntypedCallNeed();
						for (argument in arguments)
							addCrossing(modulePath, "untyped-call-argument", argument, Context.getType("Dynamic")); // dynamic-usage-guard: allow an untyped call passes untyped arguments
					case TBinop(OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target):
						var index = dynamicElementIndex(target);
						if (index != null)
							addCrossing(modulePath, "dynamic-index-boundary", index, Context.getType("Dynamic")); // dynamic-usage-guard: allow the write of an untyped element passes the index untyped
					case _:
				}
				switch (current.expr) {
					case TBlock(expressions):
						for (child in expressions) {
							visit(child, false, false, false, expectedReturn);
							if (TypedExprControlFlow.stopsFollowingStatements(child))
								break;
						}
						return;
					case TFunction(fn):
						// Method declarations were recorded from their ClassField signature above. Re-adding
						// the root TFunction arguments/result creates duplicate semantic rows at a second,
						// broader position. Nested TFunction nodes remain real first-class function values.
						if (!rootFunction) {
							for (index in 0...fn.args.length)
								addType(modulePath, "function-arg-" + index, fn.args[index].v.t, current.pos);
							addType(modulePath, "function-result", fn.t, current.pos);
							addCapturedValueNeeds(fn, current.pos);
						}
						var expectedFunctionResult = contextualFunctionReturnByExpression.get(current);
						if (expectedFunctionResult == null)
							expectedFunctionResult = fn.t;
						addImplicitResultCrossing(modulePath, fn.expr, expectedFunctionResult);
						visit(fn.expr, false, false, false, expectedFunctionResult);
						return;
					case TCall(callTarget, arguments):
						addSearchNeeds(callTarget, current.pos);
						var callableTarget = TypedCallableTarget.transparent(callTarget);
						var relatedModulePath = callableOwnerPath(callableTarget);
						var intrinsicOwner:Null<ClassType> = null;
						var intrinsicField:Null<ClassField> = null;
						var declaredCallOwner:Null<ClassType> = null;
						var declaredCallField:Null<ClassField> = null;
						var declaredCallIsStatic = false;
						// `super(...)`: the parent constructor whose declared defaults omitted or null slots take.
						var superConstructorOwner:Null<ClassType> = null;
						var superConstructorArguments:Array<Type> = [];
						switch (callableTarget.expr) {
							case TConst(TSuper):
								switch (TypeTools.follow(callTarget.t)) {
									case TInst(superRef, superParameters):
										superConstructorOwner = superRef.get();
										superConstructorArguments = constructorArgumentTypes(superRef, superParameters);
									case _:
								}
							case TField(_, FStatic(ownerRef, fieldRef)):
								intrinsicOwner = ownerRef.get();
								intrinsicField = fieldRef.get();
								declaredCallOwner = intrinsicOwner;
								declaredCallField = intrinsicField;
								declaredCallIsStatic = true;
							case TField(_, FInstance(ownerRef, _, fieldRef)):
								declaredCallOwner = ownerRef.get();
								declaredCallField = fieldRef.get();
							case _:
						}
						// A longer array gets nulls. `resize(0)` adds none.
						var resized = GenericNeedAnalyzer.resizedOpenElement(current);
						if (resized != null && !arguments[0].expr.match(TConst(TInt(0))))
							for (seed in GenericNeedAnalyzer.needSeedsOf(resized, GenericNeed.NullValue, current.pos))
								addNeedSeed(seed);
						var stdStringCall = intrinsicOwner != null && intrinsicField != null && intrinsicOwner.pack.length == 0
							&& intrinsicOwner.name == "Std" && intrinsicField.name == "string";
						var stdIsOfTypeCall = intrinsicOwner != null && intrinsicField != null && intrinsicOwner.pack.length == 0
							&& intrinsicOwner.name == "Std" && intrinsicField.name == "isOfType";
						// `array.join(separator)` and `array.toString()` format each element as `Std.string` does
						// (RustCompiler.compileArrayFormattingCall, haxe_rust-iy0q). Nested arrays are formatted as
						// arrays, so only the innermost element can be boxed; that happens at the call, so its
						// decision is saved at the call's position. Lowering keeps hxrt's own join only for an
						// element that `Std.string` would not box, so the two sides agree.
						if (declaredCallOwner != null && declaredCallField != null && declaredCallOwner.pack.length == 0
							&& declaredCallOwner.name == "Array" && (declaredCallField.name == "join" || declaredCallField.name == "toString")) {
							switch (callableTarget.expr) {
								case TField(arrayValue, FInstance(_, _, _)):
									var elementType = RepresentationTypeAnalyzer.formattedArrayLeafElementType(arrayValue.t);
									if (elementType != null && !RepresentationTypeAnalyzer.formatsElementWithToString(elementType, current.pos)
										&& addGenericTextNeeds(elementType, current.pos))
										addCrossing(modulePath, "string-format-element-boundary", {expr: TIdent("__hx_item"), t: elementType, pos: current.pos},
											Context.getType("Dynamic"), relatedModulePath); // dynamic-usage-guard: allow the boundary type of a generic array element formatted through Dynamic
									else if (elementType != null
										&& RepresentationTypeAnalyzer.stringFormattingBoxes(elementType, current.pos, nullableStringCompat, classHasSubclasses))
										addCrossing(modulePath, "array-format-element-boundary", {expr: TIdent("__hx_item"), t: elementType, pos: current.pos},
											Context.getType("Dynamic"), relatedModulePath); // dynamic-usage-guard: allow the boundary type of an array element formatted through Dynamic
								case _:
							}
						}
						var traceCall = intrinsicOwner != null && intrinsicField != null && intrinsicOwner.pack.join(".") == "haxe"
							&& intrinsicOwner.name == "Log" && intrinsicField.name == "trace";
						var tracePosition = traceCall ? TraceCall.known(arguments) : null;
						// Another position goes through Haxe's own function, like any call.
						traceCall = tracePosition != null;
						// The exact `rust.Vec.of([...])` intrinsic consumes only the array-literal elements and
						// lowers them directly to `vec![...]`. The Haxe Array wrapper never materializes and
						// therefore must not create a false Haxe Array representation or no-hxrt requirement.
						var rustVecLiteralCall = intrinsicOwner != null
							&& intrinsicField != null
							&& intrinsicOwner.isExtern
							&& intrinsicOwner.name == "Vec"
							&& (intrinsicOwner.pack.join(".") == "rust" || intrinsicOwner.module == "rust.Vec")
							&& intrinsicField.getHaxeName() == "of";
						var directReflectField:Null<ClassField> = null;
						var reflectOperation = intrinsicOwner != null && intrinsicField != null && intrinsicOwner.pack.length == 0
							&& intrinsicOwner.name == "Reflect" ? intrinsicField.name : "";
						var constantReflectName = false;
						if ((reflectOperation == "field" || reflectOperation == "setField") && arguments.length >= 2) {
							var fieldName:Null<String> = switch (unwrapMetaParen(arguments[1]).expr) {
								case TConst(TString(value)): value;
								case _: null;
							};
							constantReflectName = fieldName != null;
							if (constantReflectName && (reflectOperation == "field" || writesReflectFieldDirectly(arguments[0], classHasSubclasses)))
								directReflectField = reflectedVariableField(arguments[0], fieldName);
						}
						if (["callMethod", "isFunction", "compareMethods", "makeVarArgs", "getProperty", "setProperty"].contains(reflectOperation))
							addUntypedCallNeed();
						if (reflectOperation == "hasField" && arguments.length >= 2)
							constantReflectName = switch (unwrapMetaParen(arguments[1]).expr) {
								case TConst(TString(_)): true;
								case _: false;
							};
						if (reflectOperation == "field" && directReflectField != null)
							addAnchoredCrossing(modulePath, "reflect-field-result-boundary", current, reflectedFieldType(arguments[0].t, directReflectField), Context.getType("Dynamic")); // dynamic-usage-guard: allow Reflect.field returns a Haxe Dynamic value
						if (reflectOperation == "setField" && directReflectField != null && arguments.length >= 3) {
							var anonymousWrite = RepresentationTypeAnalyzer.classify(arguments[0].t, nullableStringCompat, classHasSubclasses)
								== RustSourceValueKind.SourceAnonymousObject;
							if (anonymousWrite && rejectAnonymousBorrowedField(directReflectField.name, directReflectField.type, arguments[2]))
								return;
							if (anonymousWrite)
								addCrossing(modulePath, "reflect-field-write-shape-boundary", arguments[2], directReflectField.type);
							var writeBoundary = anonymousWrite ? Context.getType("Dynamic") : directReflectField.type; // dynamic-usage-guard: allow a Reflect.setField write into an anonymous object stores Dynamic
							addCrossing(modulePath, "reflect-field-write-boundary", arguments[2], writeBoundary);
						}
						var directCallableTarget = switch (callableTarget.expr) {
							case TField(_, FStatic(_, fieldRef)) | TField(_, FInstance(_, _, fieldRef)):
								var field = fieldRef.get();
								field != null && switch (field.kind) {
									case FMethod(_): true;
									case _: false;
								};
							case TField(_, FEnum(_, _)): true;
							case _: false;
						};
						// When the target is immediately invoked, transparent metadata/parenthesis/cast wrappers
						// remain call syntax rather than stored function values. Visit the structural target itself
						// with suppression so recursive traversal cannot re-materialize the wrapped constructor.
						visit(directCallableTarget ? callableTarget : callTarget, false, directCallableTarget, false, expectedReturn);
						// `super` is typed as the parent class, not a function: its arguments take the parent
						// constructor's parameter types.
						var expectedArguments = superConstructorOwner != null ? superConstructorArguments : functionArgumentTypes(callTarget.t);
						switch (callableTarget.expr) {
							case TField(_, FEnum(_, enumField)):
								expectedArguments = untypedCaseArguments(current, enumField) ?? expectedArguments;
							case _:
						}
						var defaultExpressions:Array<Null<TypedExpr>> = [];
						if (declaredCallOwner != null && declaredCallField != null) {
							switch (declaredCallField.kind) {
								case FMethod(_):
									var functionData = declaredCallField.findFuncData(declaredCallOwner, declaredCallIsStatic);
									if (functionData != null && functionData.args != null)
										defaultExpressions = [for (argument in functionData.args) argument.expr];
								case _:
							}
						} else if (superConstructorOwner != null && superConstructorOwner.constructor != null) {
							var superConstructor = superConstructorOwner.constructor.get();
							var functionData = superConstructor == null ? null : superConstructor.findFuncData(superConstructorOwner, false);
							if (functionData != null && functionData.args != null)
								defaultExpressions = [for (argument in functionData.args) argument.expr];
						}
						// Saves the representation actions of the default that slot `index` takes (omitted or a
						// literal null), under the replay family lowering uses for that default.
						function registerCallDefault(index:Int):Void {
							var defaultExpression = defaultExpressions[index];
							var defaultType:Null<Type> = superConstructorOwner != null
								? (index < superConstructorArguments.length ? superConstructorArguments[index] : null)
								: (index < expectedArguments.length ? expectedArguments[index] : null);
							if (defaultType == null)
								return;
							var defaultOwner = superConstructorOwner != null ? superConstructorOwner : declaredCallOwner;
							if (defaultOwner == null || (superConstructorOwner == null && declaredCallField == null))
								return;
							var family = superConstructorOwner != null ? TypedExprReplayFamily.constructorDefault(superConstructorOwner, index) : TypedExprReplayFamily.methodDefault(declaredCallOwner,
								declaredCallField, index);
							var definitionModulePath = moduleName(defaultOwner.module, defaultOwner.pack, defaultOwner.name);
							var label = superConstructorOwner != null ? "constructor-default-" : "function-default-";
							scanReplayedDefinition(defaultOwner, definitionModulePath, family, defaultExpression, () -> {
								addCrossing(definitionModulePath, label + index + "-boundary", defaultExpression, defaultType);
								scanExpr(definitionModulePath, defaultExpression, false);
							});
						}
						for (index in 0...arguments.length) {
							var argument = arguments[index];
							if (rustVecLiteralCall) {
								var restValues:Null<Array<TypedExpr>> = switch (unwrapMetaParen(argument).expr) {
									case TArrayDecl(values): values;
									case _: null;
								}
								if (restValues != null) {
									var elementType = switch (TypeTools.follow(current.t)) {
										case TInst(_, parameters) if (parameters.length == 1): parameters[0];
										case _: null;
									}
									for (value in restValues) {
										if (elementType != null)
											addCrossing(modulePath, "rust-vec-literal-element-boundary", value, elementType, relatedModulePath);
										visit(value, false, false, true, expectedReturn);
									}
									continue;
								}
							}
							// Haxe adds a compiler-created `{fileName, lineNumber, ...}` argument to `haxe.Log.trace`.
							// Rust trace lowering prints its texts directly and never constructs that record.
							if (traceCall && index > 0) {
								for (extra in tracePosition.extra) {
									var formatted = RepresentationTypeAnalyzer.toStringFormattedValue(extra);
									if (formatted == null)
										addCrossing(modulePath, "trace-boundary", extra, Context.getType("Dynamic"), relatedModulePath); // dynamic-usage-guard: allow a traced value is formatted through Dynamic
									visit(formatted != null ? formatted : extra, false, false, true, expectedReturn);
								}
								continue;
							}
							// A literal `null` in a slot with a call-site-safe default (a skipped optional argument)
							// takes the default, exactly as an omitted one does.
							if (index < defaultExpressions.length && TypedExprEmissionPolicy.slotTakesDefault(argument, defaultExpressions[index])) {
								registerCallDefault(index);
								continue;
							}
							var directReflectReceiver = index == 0 && (directReflectField != null
								&& (reflectOperation == "field" || reflectOperation == "setField")
								|| reflectOperation == "hasField" && constantReflectName && hasStaticReflectField(arguments[0], arguments[1]));
							var directReflectValue = index == 2 && directReflectField != null && reflectOperation == "setField";
							// `Reflect.compare` of anything but two numbers or two strings compares two Dynamic values.
							var reflectCompare = reflectOperation == "compare" && arguments.length == 2;
							if (reflectOperation == "copy")
								addCrossing(modulePath, "reflect-copy-boundary", argument, Context.getType("Dynamic")); // dynamic-usage-guard: allow Reflect.copy reads any record
							if (reflectCompare && !isDirectReflectCompare(arguments[0].t, arguments[1].t, nullableStringCompat))
								addCrossing(modulePath, "reflect-compare-" + index + "-boundary", argument, Context.getType("Dynamic")); // dynamic-usage-guard: allow Reflect.compare orders values of any type
							// `Std.isOfType` is a typed compiler intrinsic: its value and type-token arguments are
							// inspected directly and never boxed merely because the Haxe signature says Dynamic.
							// Only the untyped form of a type parameter's value says what it is.
							if (stdIsOfTypeCall && index == 0 && GenericNeedAnalyzer.openParameter(GenericNeedAnalyzer.withoutNull(argument.t)) != null)
								addGenericNeeds("is-of-type", argument.t, TDynamic(null), argument.pos);
							var needsSavedCrossing = !stdIsOfTypeCall && !directReflectReceiver && !directReflectValue && (!stdStringCall
								|| RepresentationTypeAnalyzer.stringFormattingNeedsDynamic(argument.t, nullableStringCompat, classHasSubclasses)
								|| isUntypedControlValue(argument))
								&& !reflectCompare && reflectOperation != "copy"
								&& !(reflectOperation == "compareMethods" && staticMethodsAreSame(arguments) != null);
							// `Std.string(obj)` and `trace(obj)` call the value's `toString` directly, so the value is
							// visited without its implicit cast to Dynamic and saves no boxing decision.
							var formattedValue = (stdStringCall || traceCall) && index == 0 ? RepresentationTypeAnalyzer.toStringFormattedValue(argument) : null;
							if (formattedValue != null) {
								visit(formattedValue, false, false, true, expectedReturn);
								continue;
							}
							// `Type.enumIndex(color)` asks a value of a known enum directly.
							var enumValue = intrinsicOwner != null && intrinsicOwner.module == "Type" && EnumValueArgument.isReader(intrinsicField.name)
								? EnumValueArgument.known(intrinsicField.name, argument) : null;
							if (enumValue != null) {
								if (intrinsicField.name == "enumParameters")
									switch (TypeTools.follow(enumValue.t)) {
										case TEnum(enumRef, values):
											// `Node(left, right)` holds the enum itself, too.
											addBoxNeeds(enumValue.t, argument.pos);
											for (held in values)
												addBoxNeeds(held, argument.pos);
											// `Arr(items:Array<T>)` boxes an array of `T`, not a `T`.
											for (constructor in enumRef.get().constructs)
												switch (TypeTools.follow(EnumCaseValues.constructorType(constructor, enumValue.t))) {
													case TFun(parts, _):
														for (part in parts)
															addBoxNeeds(part.t, argument.pos);
													case _:
												}
										case _:
									}
								visit(enumValue, false, false, true, expectedReturn);
								continue;
							}
							// The text of a type parameter's value comes from the Dynamic form of its concrete type.
							if (stdStringCall && index == 0 && addGenericTextNeeds(argument.t, argument.pos))
								addCrossing(modulePath, "string-format-boundary", argument, expectedArguments[index], relatedModulePath);
							if (index < expectedArguments.length && needsSavedCrossing)
								addCrossing(modulePath, "call-argument-" + index + "-boundary", argument, expectedArguments[index], relatedModulePath);
							// A direct argument is a materialized value even when its syntax is a control
							// expression such as `if` or `switch`. Its resulting type may be Dynamic even
							// though every branch has a more concrete type.
							visit(argument, false, false, true, expectedReturn);
						}
						var slotCount = superConstructorOwner != null ? superConstructorArguments.length : expectedArguments.length;
						for (index in arguments.length...slotCount) {
							var defaultExpression = index < defaultExpressions.length ? defaultExpressions[index] : null;
							if (TypedExprEmissionPolicy.slotTakesDefault(null, defaultExpression))
								registerCallDefault(index);
						}
						return;
					case TNew(classRef, typeParameters, arguments):
						// Each step of `items.keyValueIterator()` gives a record that stores the element.
						if (isTraitObject(current.t) || classRef.get().module == "haxe.iterators.ArrayKeyValueIterator")
							addSharedObjectNeeds(current.t, current.pos);
						else if (classRef.get().module == "haxe.iterators.ArrayIterator")
							addCopyNeeds(current.t, current.pos);
						var expectedArguments = constructorArgumentTypes(classRef, typeParameters);
						var defaultExpressions:Array<Null<TypedExpr>> = [];
						var constructedClass = classRef == null ? null : classRef.get();
						if (constructedClass != null && constructedClass.constructor != null) {
							var constructor = constructedClass.constructor.get();
							var functionData = constructor == null ? null : constructor.findFuncData(constructedClass, false);
							if (functionData != null && functionData.args != null)
								defaultExpressions = [for (argument in functionData.args) argument.expr];
						}
						function registerConstructorDefault(index:Int):Void {
							var defaultExpression = defaultExpressions[index];
							if (constructedClass == null || index >= expectedArguments.length)
								return;
							var family = TypedExprReplayFamily.constructorDefault(constructedClass, index);
							var definitionModulePath = moduleName(constructedClass.module, constructedClass.pack, constructedClass.name);
							scanReplayedDefinition(constructedClass, definitionModulePath, family, defaultExpression, () -> {
								addCrossing(definitionModulePath, "constructor-default-" + index + "-boundary", defaultExpression,
									expectedArguments[index]);
								scanExpr(definitionModulePath, defaultExpression, false);
							});
						}
						for (index in 0...arguments.length) {
							var argument = arguments[index];
							// A literal `null` in a slot with a call-site-safe default takes the default.
							if (index < defaultExpressions.length && TypedExprEmissionPolicy.slotTakesDefault(argument, defaultExpressions[index])) {
								registerConstructorDefault(index);
								continue;
							}
							if (index < expectedArguments.length)
								addCrossing(modulePath, "constructor-argument-" + index + "-boundary", argument, expectedArguments[index]);
							visit(argument, false, false, true, expectedReturn);
						}
						for (index in arguments.length...expectedArguments.length) {
							var defaultExpression = index < defaultExpressions.length ? defaultExpressions[index] : null;
							if (TypedExprEmissionPolicy.slotTakesDefault(null, defaultExpression))
								registerConstructorDefault(index);
						}
						return;
					case TVar(variable, initializer):
						if (variable != null) {
							rejectLocalGenericFunction(variable, current.pos);
							addType(modulePath, "local-" + variable.id, variable.t, current.pos);
							if (initializer != null) {
								noteNullLocal(variable, initializer);
								addCrossing(modulePath, "local-initializer-boundary", initializer, variable.t);
							}
						}
					case TField(_, FStatic(ownerRef, fieldRef)):
						var owner = ownerRef.get();
						var field = fieldRef.get();
						// `list.sort(Reflect.compare)`: the generated closure boxes both arguments.
						if (field.name == "compare" && owner.module == "Reflect")
							for (type in functionArgumentTypes(current.t))
								addBoxNeeds(type, current.pos);
						var inlineInitializer = TypedExprEmissionPolicy.staticReadOnlyConstantExpr(field);
						if (owner != null && field != null && inlineInitializer != null) {
							var family = TypedExprReplayFamily.staticReadOnly(owner, field);
							var definitionModulePath = moduleName(owner.module, owner.pack, owner.name);
							scanReplayedDefinition(owner, definitionModulePath, family, inlineInitializer, () -> {
								addCrossing(definitionModulePath, "static-readonly-boundary", inlineInitializer, field.type);
								scanExpr(definitionModulePath, inlineInitializer, false);
							});
						}
					case TArray(array, index)
						if (RepresentationTypeAnalyzer.classify(array.t, nullableStringCompat, classHasSubclasses) == RustSourceValueKind.SourceDynamic):
						var uncastIndex = index;
						var keepPeeling = true;
						while (keepPeeling) {
							var unwrapped = unwrapMetaParen(uncastIndex);
							switch (unwrapped.expr) {
								case TCast(inner, _): uncastIndex = inner;
								case _: keepPeeling = false;
							}
						}
						var directStringIndex = isStringFamily(uncastIndex.t) || isStringFamily(index.t);
						if (!directStringIndex && !TypeHelper.isInt(TypeTools.follow(index.t)))
							addCrossing(modulePath, "dynamic-index-boundary", index, Context.getType("Dynamic")); // dynamic-usage-guard: allow indexing a Dynamic value passes the index as Dynamic
					case TField(receiver, _) if (GenericNeedAnalyzer.withConstrainedReceiver(current) != current):
						addConstraintNeeds(receiver);
					case TField(_, FAnon(fieldRef)):
						addRecordReadNeeds(fieldRef.get(), current.pos);
					case TBinop(OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, _, _) | TSwitch(_, _, _) if (GenericNeedAnalyzer.textOperands(current).length > 0):
						for (operand in GenericNeedAnalyzer.textOperands(current))
							addConstraintNeeds(operand);
					case TBinop(OpAssign, left, right):
						var expected = left.t;
						// `item.value = s` with `T:{var value:String;}` writes the field of the record that `item` is used as.
						var target = GenericNeedAnalyzer.withConstrainedReceiver(unwrapMetaParen(left));
						switch (unwrapMetaParen(left).expr) {
							case TField(receiver, _) if (target != unwrapMetaParen(left)): addConstraintNeeds(receiver);
							case _:
						}
						switch (target.expr) {
							// `new haxe.ds.Vector<Shade>(3)` sets the length of a new array: its slots start as null.
							case TField(array, FInstance(_, _, fieldRef))
								if (fieldRef.get().name == "length" && GenericNeedAnalyzer.arrayElement(array.t) != null):
								addEnumNull(GenericNeedAnalyzer.arrayElement(array.t));
								// A new slot is a copy of the start value.
								for (needs in [cast((GenericNeed.Start : Int) | GenericNeed.NullValue), GenericNeed.Clone])
									for (seed in GenericNeedAnalyzer.needSeedsOf(GenericNeedAnalyzer.arrayElement(array.t), needs, current.pos))
										addNeedSeed(seed);
							case TField(receiver, FAnon(fieldRef))
								if (RepresentationTypeAnalyzer.classify(receiver.t, nullableStringCompat, classHasSubclasses)
									== RustSourceValueKind.SourceAnonymousObject):
								var field = fieldRef.get();
								if (field != null && rejectAnonymousBorrowedField(field.name, field.type, right))
									return;
								if (field != null)
									addCrossing(modulePath, "anonymous-assignment-shape-boundary", right, field.type);
								expected = Context.getType("Dynamic"); // dynamic-usage-guard: allow the analysis records the crossing into the Haxe Dynamic type
							// Haxe leaves the type of `untyped[index]` open.
							case TArray(array, _) if (isSourceDynamic(array.t)):
								expected = Context.getType("Dynamic"); // dynamic-usage-guard: allow the element of an untyped array is untyped
							case _:
						}
						addCrossing(modulePath, "assignment-boundary", right, expected);
						switch (unwrapMetaParen(left).expr) {
							case TLocal(local): noteNullLocal(local, right);
							case _:
						}
						var writeTarget = unwrapMetaParen(left);
						switch (writeTarget.expr) {
							case TField(receiver, _):
								visit(receiver, false, false, false, expectedReturn);
							case TArray(array, index):
								if (isSourceDynamic(array.t))
									addCrossing(modulePath, "dynamic-index-boundary", index, Context.getType("Dynamic")); // dynamic-usage-guard: allow writing through an untyped value passes the index untyped
								visit(array, false, false, false, expectedReturn);
								visit(index, false, false, true, expectedReturn);
							case TLocal(_):
							case _:
								visit(left, false, false, false, expectedReturn);
						}
						visit(right, false, false, true, expectedReturn);
						return;
					case TBinop(OpEq, left, right) | TBinop(OpNotEq, left, right):
						addEqualityNeeds(left, right, current.pos);
						addEnumNullTest(left, right);
						addEnumNullTest(right, left);
						var leftDynamic = RepresentationTypeAnalyzer.classify(left.t, nullableStringCompat, classHasSubclasses)
							== RustSourceValueKind.SourceDynamic;
						var rightDynamic = RepresentationTypeAnalyzer.classify(right.t, nullableStringCompat, classHasSubclasses)
							== RustSourceValueKind.SourceDynamic;
						if (leftDynamic && !rightDynamic)
							addCrossing(modulePath, "dynamic-equality-right-boundary", right, Context.getType("Dynamic")); // dynamic-usage-guard: allow equality with a Dynamic operand compares through Dynamic
						if (rightDynamic && !leftDynamic)
							addCrossing(modulePath, "dynamic-equality-left-boundary", left, Context.getType("Dynamic")); // dynamic-usage-guard: allow equality with a Dynamic operand compares through Dynamic
					case TBinop(OpLt | OpLte | OpGt | OpGte, left, right):
						addDynamicOperatorCrossings(modulePath, "dynamic-comparison", left, right);
					case TBinop(OpAdd, left, right)
						if (!isStringFamily(current.t) && !isStringFamily(left.t) && !isStringFamily(right.t)
							&& isSourceDynamic(current.t)):
						addDynamicOperatorCrossings(modulePath, "dynamic-addition", left, right);
					case TBinop(OpAssignOp(OpAdd), left, right)
						if (!isStringFamily(left.t) && !isStringFamily(right.t) && (isSourceDynamic(left.t) || dynamicElementIndex(left) != null)):
						// `d += value` is lowered as `d = d + value` (haxe_rust-d61q).
						addDynamicOperatorCrossings(modulePath, "dynamic-addition", left, right);
					case TArrayDecl(values):
						var elementType = arrayElementType(current.t);
						if (elementType != null)
							for (value in values)
								addCrossing(modulePath, "array-element-boundary", value, elementType);
					case TBinop(OpAdd, left, right) if (isStringFamily(current.t) || isStringFamily(left.t) || isStringFamily(right.t)):
						// A side with `toString` is formatted by calling it, never through Dynamic.
						if (!isStringFamily(left.t) && !RepresentationTypeAnalyzer.formatsWithToString(left))
							addCrossing(modulePath, "string-concat-left-boundary", left, Context.getType("Dynamic")); // dynamic-usage-guard: allow string concatenation converts the operand through Dynamic
						if (!isStringFamily(right.t) && !RepresentationTypeAnalyzer.formatsWithToString(right))
							addCrossing(modulePath, "string-concat-right-boundary", right, Context.getType("Dynamic")); // dynamic-usage-guard: allow string concatenation converts the operand through Dynamic
					case TBinop(OpAssignOp(OpAdd), left, right)
						if (isStringFamily(current.t) || isStringFamily(left.t) || isStringFamily(right.t)):
						// The text that `d += "text"` stores in an untyped `d`.
						if (isStringFamily(right.t) && (isSourceDynamic(left.t) || dynamicElementIndex(left) != null))
							addCrossing(modulePath, "dynamic-text-append", {expr: current.expr, t: right.t, pos: current.pos}, Context.getType("Dynamic")); // dynamic-usage-guard: allow the new text is stored untyped
						if (!isStringFamily(right.t) && !RepresentationTypeAnalyzer.formatsWithToString(right))
							addCrossing(modulePath, "string-append-boundary", right, Context.getType("Dynamic")); // dynamic-usage-guard: allow string concatenation converts the operand through Dynamic
					case TReturn(value) if (value != null && expectedReturn != null):
						addCrossing(modulePath, "return-boundary", returnedValue(value), expectedReturn, null, value);
					case TThrow(value) if (value != null && !TypedExprEmissionPolicy.throwsCaughtException(value)):
						addCrossing(modulePath, "throw-boundary", value, Context.getType("Dynamic")); // dynamic-usage-guard: allow Haxe throws a value as Dynamic
					case TCast(value, _):
						// `cast a > b` with nothing that says what it becomes gives an untyped value.
						var target = TypeTools.follow(current.t).match(TMono(_)) ? Context.getType("Dynamic") : current.t; // dynamic-usage-guard: allow an undecided cast target is untyped
						addCrossing(modulePath, "cast-boundary", value, target);
						if (GenericNeedAnalyzer.castsToParameter(value, target)) {
							// `cast widget` as a `T` goes through an untyped value (haxe_rust-dk4j).
							addGenericNeeds("cast-to-parameter", value.t, TDynamic(null), current.pos);
							addUntypedReadNeeds(target, current.pos);
						}
					case TObjectDecl(fields):
						var declaredFields:Map<String, Type> = [];
						switch (TypeTools.follow(current.t)) {
							case TAnonymous(anonymousRef):
								var anonymous = anonymousRef.get();
								if (anonymous != null && anonymous.fields != null)
									for (declared in anonymous.fields)
										declaredFields.set(declared.name, declared.type);
							case _:
						}
						for (field in fields) {
							var declaredType = declaredFields.get(field.name);
							if (declaredType != null && rejectAnonymousBorrowedField(field.name, declaredType, field.expr))
								return;
							if (declaredType != null)
								addCrossing(modulePath, "anonymous-field-" + field.name + "-shape-boundary", field.expr, declaredType);
							addCrossing(modulePath, "anonymous-field-" + field.name + "-boundary", field.expr, Context.getType("Dynamic")); // dynamic-usage-guard: allow a field of an anonymous object typed Dynamic stores Dynamic
						}
						if (rejectAnonymousBorrowedShape(current.t, current))
							return;
						if (RepresentationTypeAnalyzer.classify(current.t, nullableStringCompat, classHasSubclasses)
							== RustSourceValueKind.SourceDynamic) {
							var origin = originAt(modulePath, current.pos);
							if (origin != null) {
								var info = Context.getPosInfos(current.pos);
								addDecision(RepresentationTypeAnalyzer.decideSourceKind(modulePath + "#anonymous-object@" + info.min + ":" + info.max,
									RustSourceValueKind.SourceAnonymousObject, false, origin));
							}
						}
					case _:
				}
				TypedExprTools.iter(current, child -> visit(child, false, false, false, expectedReturn));
			}
			visit(root, fieldRoot, false);
		}

		function scanFields(modulePath:String, owner:ClassType, fields:Array<ClassField>, staticFields:Array<ClassField>):Void {
			if (fields == null)
				return;
			function fieldKey(field:ClassField):String {
				var position = Context.getPosInfos(field.pos);
				return field.name + "\u0000" + position.file + "\u0000" + position.min + "\u0000" + position.max;
			}
			var staticFieldKeys:Map<String, Bool> = [];
			if (staticFields != null)
				for (field in staticFields)
					if (field != null)
						staticFieldKeys.set(fieldKey(field), true);
			var constructorKey:Null<String> = null;
			if (owner != null && owner.constructor != null) {
				var constructor = owner.constructor.get();
				if (constructor != null)
					constructorKey = fieldKey(constructor);
			}
			for (field in fields) {
				if (field == null)
					continue;
				var method = switch (field.kind) {
					case FMethod(_): true;
					case _: false;
				};
				switch (field.type) {
					case TFun(parameters, result) if (method):
						for (index in 0...parameters.length)
							addType(modulePath, field.name + "-parameter-" + index, parameters[index].t, field.pos);
						addType(modulePath, field.name + "-result", result, field.pos);
					case _:
						addType(modulePath, "field-" + field.name, field.type, field.pos);
				}
				var expression = reflaxe.rust.TypedFieldBodies.read(owner, field);
				if (!method && expression == null && !owner.isExtern && !owner.isInterface
					&& (staticFieldKeys.exists(fieldKey(field)) || !constructorAssigns(owner, field)))
					addEnumNull(field.type);
				if (expression != null) {
					var inlineStatic = staticFieldKeys.exists(fieldKey(field)) && TypedExprEmissionPolicy.staticReadOnlyConstantExpr(field) != null;
					if (!inlineStatic) {
						if (!method)
							addCrossing(modulePath, "field-initializer-" + field.name + "-boundary", expression, field.type);
						if (constructorKey != null && fieldKey(field) == constructorKey) {
							var family = TypedExprReplayFamily.constructorBody(owner);
							withReplayFamily(family, () -> scanExpr(modulePath, expression, method));
						} else if (method && owner != null && !staticFieldKeys.exists(fieldKey(field))
							&& TypedExprReplayFamily.instanceMethodBodyFor(owner, field) != null) {
							// Every emitted copy of an instance method body replays these decisions.
							var family = TypedExprReplayFamily.instanceMethodBodyFor(owner, field);
							withReplayFamily(family, () -> scanExpr(modulePath, expression, method));
						} else {
							scanExpr(modulePath, expression, method);
						}
						// Owned local arrays (haxe_rust-wmo1) are saved only for bodies lowering will emit, once
						// each: an extern class is never emitted, and an abstract's implementation class is
						// visited both directly and through its abstract.
						if (method && owner != null && !owner.isExtern && !ownedArrayBodiesCollected.exists(fieldKey(field))) {
							ownedArrayBodiesCollected.set(fieldKey(field), true);
							// The code of an abstract uses the parameters of the abstract itself.
							var parameters = switch (owner.kind) {
								case KAbstractImpl(abstractRef): field.params.concat(abstractRef.get().params);
								case _: field.params;
							};
							if (parameters.length > 0 && !field.meta.has(":generic"))
								for (seed in GenericReuseAnalyzer.seedsOf(parameters, expression))
									current.genericNeedSeeds.push(seed);
							collectOwnedLocalArrays(modulePath, fieldKey(field), expression);
						}
					}
				}
			}
		}

		// An abstract's implementation class is a module type of its own and is also reached through the
		// abstract. Scanning it twice saved each Dynamic crossing in its methods twice, and lowering
		// consumes only one (haxe_rust-8r8a review). Each class is scanned once, at its first visit.
		var scannedClasses:Map<String, Bool> = [];
		function firstScan(classType:ClassType):Bool {
			var key = classType.module + "|" + classType.pack.join(".") + "." + classType.name;
			if (scannedClasses.exists(key))
				return false;
			scannedClasses.set(key, true);
			return true;
		}

		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(classRef):
					var classType = classRef.get();
					// A class that dead-code elimination removed is never reused: its member list can no longer
					// be asked by key, and it may come back with members without being typed again.
					var neverReuse = classType != null
						&& (classType.kind.match(KGenericInstance(_, _) | KAbstractImpl(_)) || isKept == null || !isKept(classType));
					if (classType != null && firstScan(classType)
						&& beginUnit("class:" + classType.module + "|" + typePath(classType.pack, classType.name), classType, neverReuse)) {
						// Dead-code elimination can remove fields without typing the class again. A unit that is never
						// reused needs no reads; an abstract implementation may not even be found by its key.
						if (!neverReuse)
							ClassShape.record(classType);
						reported = isReported == null || isReported(classType);
						if (forcedRejection != null && onInferredStructCrossing != null
							&& typePath(classType.pack, classType.name) == forcedRejection)
							onInferredStructCrossing([classType], classType.pos);
						var modulePath = moduleName(classType.module, classType.pack, classType.name);
						scanFields(modulePath, classType, TypedClassExecutableFields.collect(classType), TypedClassExecutableFields.statics(classType));
						// Read as a value, a `dynamic` method is a function that keeps its object.
						if (Lambda.exists(classType.fields.get(), field -> field.kind.match(FMethod(MethDynamic))))
							for (parameter in classType.params)
								addSharedObjectNeeds(parameter.t, classType.pos);
						reported = true;
					}
				case TAbstract(abstractRef):
					var abstractType = abstractRef.get();
					if (abstractType != null && abstractType.impl != null) {
						var implementation = abstractType.impl.get();
						if (implementation != null && firstScan(implementation)
							&& beginUnit("class:" + implementation.module + "|" + typePath(implementation.pack, implementation.name),
								implementation, true)) {
							var modulePath = moduleName(abstractType.module, abstractType.pack, abstractType.name);
							scanFields(modulePath, implementation, TypedClassExecutableFields.collect(implementation), TypedClassExecutableFields.statics(implementation));
						}
					}
				case TEnumDecl(enumRef):
					var enumType = enumRef.get();
					if (enumType != null && beginUnit("enum:" + enumType.module + "|" + typePath(enumType.pack, enumType.name), enumType, false)) {
						var modulePath = moduleName(enumType.module, enumType.pack, enumType.name);
						var constructorNames = [for (name in enumType.constructs.keys()) name];
						constructorNames.sort(compareStrings);
						for (constructorName in constructorNames) {
							var constructor = enumType.constructs.get(constructorName);
							if (constructor == null)
								continue;
							switch (constructor.type) {
								case TFun(parameters, _):
									for (index in 0...parameters.length)
										addType(modulePath, "enum-" + constructorName + "-parameter-" + index, parameters[index].t, constructor.pos);
								case _:
							}
						}
					}
				case TTypeDecl(_):
			}
		}
		finishUnit();

		return summaries;
	}

	static function callableOwnerPath(callTarget:TypedExpr):String {
		if (callTarget == null)
			return "";
		return switch (TypedCallableTarget.transparent(callTarget).expr) {
			case TField(_, FStatic(ownerRef, _)) | TField(_, FInstance(ownerRef, _, _)):
				var owner = ownerRef.get();
				owner == null ? "" : typePath(owner.pack, owner.name);
			case TField(_, FEnum(ownerRef, _)):
				var owner = ownerRef.get();
				owner == null ? "" : typePath(owner.pack, owner.name);
			case _:
				"";
		};
	}

	/**
		Returns a directly readable variable field selected by a constant reflection name.

		Why / What / How
		- The backend replaces constant-name class and anonymous-object reflection with a normal typed field
		  read, so the receiver never crosses into Dynamic while the result may still do so.
		- Inspect only typed instance/anonymous declarations and admit only stored variables; method and
		  computed shapes keep their ordinary reflection behavior.
		- Match both the declared and Haxe-facing field names so early analysis mirrors lowering.
	**/
	static function reflectedVariableField(receiver:TypedExpr, fieldName:String):Null<ClassField> {
		if (receiver == null || fieldName == null)
			return null;
		var fields:Array<ClassField> = switch (TypeTools.follow(receiver.t)) {
			case TInst(classRef, _):
				var classType = classRef.get();
				// The field exists only if dead-code elimination kept it (step 9c reuses summaries by reads).
				if (classType != null)
					ClassShape.record(classType);
				// `length` of a String or an Array is not a stored field; the run-time lookup knows it.
				classType == null || classType.isExtern || classType.fields == null ? [] : classType.fields.get();
			case TAnonymous(anonymousRef):
				var anonymous = anonymousRef.get();
				anonymous == null || anonymous.fields == null ? [] : anonymous.fields;
			case _:
				[];
		};
		for (field in fields) {
			if (field == null || field.name != fieldName && field.getHaxeName() != fieldName)
				continue;
			return switch (field.kind) {
				case FVar(_, _): field;
				case _: null;
			};
		}
		return null;
	}

	/** Whether both arguments of `Reflect.compareMethods` name the same static method, or null when one is not such a name. **/
	public static function staticMethodsAreSame(arguments:Array<TypedExpr>):Null<Bool> {
		var names = [
			for (argument in arguments)
				switch (unwrapMetaParen(argument).expr) {
					case TField(_, FStatic(ownerRef, fieldRef)) if (fieldRef.get().kind.match(FMethod(_))):
						ownerRef.toString() + "." + fieldRef.get().name;
					case _: null;
				}
		];
		return names.length != 2 || names.contains(null) ? null : names[0] == names[1];
	}

	/**
		Whether `Reflect.hasField(receiver, "name")` is true by the receiver's type alone.

		A type that does not declare the field says nothing: the value can be of a subclass that does, or a
		record with more fields. The run-time lookup answers then.
	**/
	public static function hasStaticReflectField(receiver:TypedExpr, name:TypedExpr):Bool {
		var fieldName = switch (unwrapMetaParen(name).expr) {
			case TConst(TString(value)): value;
			case _: return false;
		};
		var fields = switch (TypeTools.follow(receiver.t)) {
			case TInst(classRef, _):
				ClassShape.record(classRef.get());
				classRef.get().fields.get();
			case TAnonymous(anonymousRef): anonymousRef.get().fields;
			case _: [];
		};
		for (field in fields)
			if (field.getHaxeName() == fieldName || field.name == fieldName)
				return !field.meta.has(":optional");
		return false;
	}

	/** The type of a declared field in an object of type `receiver`: an `Int` for `value:T` of a `Box<Int>`. **/
	public static function reflectedFieldType(receiver:Type, field:ClassField):Type {
		return switch (TypeTools.follow(receiver)) {
			case TInst(_.get() => owner, given) if (owner.params.length > 0 && owner.params.length == given.length):
				TypeTools.applyTypeParameters(field.type, owner.params, given);
			case _: field.type;
		};
	}

	/** Whether `Reflect.compare` compares two numbers or two strings, which needs no Dynamic value. **/
	public static function isDirectReflectCompare(left:Type, right:Type, nullableStrings:Bool):Bool {
		function isText(type:Type):Bool
			return PrintedStdTypes.isString(type) && (nullableStrings || !RepresentationTypeAnalyzer.isNullWrapper(type));
		return RepresentationTypeAnalyzer.isPlainNumericType(left) && RepresentationTypeAnalyzer.isPlainNumericType(right)
			|| isText(left) && isText(right);
	}

	/**
		Whether `Reflect.setField` with a constant name can write the declared field directly. The value of a
		class with subclasses is a trait object, whose fields only the run-time lookup can write by name.
	**/
	public static function writesReflectFieldDirectly(receiver:TypedExpr, hasSubclasses:Null<ClassType->Bool>):Bool {
		return switch (TypeTools.follow(receiver.t)) {
			case TInst(classRef, _): hasSubclasses == null || !hasSubclasses(classRef.get());
			case _: true;
		};
	}

	static function functionArgumentTypes(type:Type):Array<Type> {
		if (type == null)
			return [];
		return switch (TypeTools.follow(type)) {
			case TFun(arguments, _): [for (argument in arguments) argument.t];
			case _: [];
		};
	}

	static function constructorArgumentTypes(classRef:Ref<ClassType>, typeParameters:Array<Type>):Array<Type> {
		if (classRef == null)
			return [];
		var classType = classRef.get();
		if (classType == null || classType.constructor == null)
			return [];
		var constructor = classType.constructor.get();
		if (constructor == null)
			return [];
		var constructorType = constructor.type;
		if (classType.params != null && typeParameters != null && classType.params.length == typeParameters.length && classType.params.length > 0)
			constructorType = TypeTools.applyTypeParameters(constructorType, classType.params, typeParameters);
		return functionArgumentTypes(constructorType);
	}

	/**
		Returns the direct representation-bearing children of one typed value.

		Why / What / How
		- Rust lowering recursively maps container arguments, function signatures, anonymous fields, and
		  typedef targets. Ignoring those children can call `rust.Vec<Dynamic>` no-runtime even though its
		  element still emits the hxrt Dynamic carrier.
		- This helper follows only structural storage edges, not class fields or method declarations, so it
		  does not turn compiler type scaffolding into invented runtime values.
		- The caller owns cycle suppression and canonical decision sorting.
	**/
	@:allow(reflaxe.rust.analyze.TypeNesting)
	static function directTypeChildren(type:Type):Array<Type> {
		var out:Array<Type> = [];
		switch (type) {
			case TMono(monomorphRef):
				var resolved = monomorphRef.get();
				if (resolved != null)
					out.push(resolved);
			case TEnum(_, parameters) | TInst(_, parameters) | TAbstract(_, parameters):
				if (parameters != null)
					for (parameter in parameters)
						out.push(parameter);
			case TType(typeRef, parameters):
				var typedefType = typeRef.get();
				if (typedefType != null) {
					var underlying = typedefType.type;
					if (typedefType.params != null && typedefType.params.length > 0 && parameters.length == typedefType.params.length)
						underlying = TypeTools.applyTypeParameters(underlying, typedefType.params, parameters);
					out.push(underlying);
				}
			case TFun(arguments, result):
				for (argument in arguments)
					out.push(argument.t);
				out.push(result);
			case TAnonymous(anonymousRef):
				var anonymous = anonymousRef.get();
				if (anonymous != null && anonymous.fields != null) {
					var fields = anonymous.fields.copy();
					fields.sort((left, right) -> compareStrings(left.name, right.name));
					for (field in fields)
						out.push(field.type);
				}
			case TDynamic(inner):
				if (inner != null)
					out.push(inner);
			case TLazy(resolve):
				var resolved = resolve();
				if (resolved != null)
					out.push(resolved);
		}
		return out;
	}

	/**
		Builds the exact source location shared by typed representation and no-hxrt operation checks.

		Why / What / How
		- Both analyzers must attribute the same Haxe expression identically, including multibyte source text.
		- Preserve an already-safe relative path or replace an absolute/classpath spelling with a logical
		  module path, then convert Haxe source-string coordinates to exact UTF-8 bytes.
		- Return `null` when either path privacy or exact source resolution cannot be proven.
	**/
	public static function originAt(modulePath:String, pos:haxe.macro.Expr.Position):Null<RustDecisionOrigin> {
		var info = Context.getPosInfos(pos);
		if (info == null || info.file == null || info.file.length == 0 || info.min < 0 || info.max < info.min)
			return null;
		// Source files do not change during one compilation, so a range resolves once (haxe_rust-sz3l).
		var key = info.file + "|" + info.min + "|" + info.max + "|" + modulePath;
		if (originsByRange.exists(key))
			return originsByRange.get(key);
		var origin = resolveOrigin(modulePath, info);
		originsByRange.set(key, origin);
		return origin;
	}

	/** `originAt` results for one compilation; cleared by `resetCaches`. */
	static var originsByRange:Map<String, Null<RustDecisionOrigin>> = [];

	/** Clears per-compilation caches; the compiler calls it at the start of each compilation. */
	public static function resetCaches():Void {
		originsByRange = [];
	}

	static function resolveOrigin(modulePath:String, info:{file:String, min:Int, max:Int}):Null<RustDecisionOrigin> {
		var stableFile = RustSourcePosition.stableSourcePath(info.file, modulePath);
		if (stableFile == null)
			return null;
		var byteRange = RustSourcePosition.utf8ByteRange(info.file, info.min, info.max);
		if (byteRange == null)
			return null;
		RustSourcePosition.rememberHaxePosition(stableFile, byteRange.startByte, byteRange.endByte);
		return RustDecisionOrigin.at(stableFile, byteRange.startByte, byteRange.endByte, modulePath);
	}

	/** `type` without typedefs; `Null<T>` stays, unlike with `TypeTools.follow`. **/
	static function openAliases(type:Type):Type {
		return switch (type) {
			case TLazy(resolve): openAliases(resolve());
			case TMono(bound) if (bound.get() != null): openAliases(bound.get());
			case TType(definition, parameters):
				var definedAs = definition.get();
				openAliases(TypeTools.applyTypeParameters(definedAs.type, definedAs.params, parameters));
			case _: type;
		};
	}

	/** Whether every constructor call gives `field` a value. **/
	static function constructorAssigns(owner:ClassType, field:ClassField):Bool {
		var constructor = owner.constructor == null ? null : owner.constructor.get();
		var body = constructor == null ? null : reflaxe.rust.TypedFieldBodies.read(owner, constructor);
		return body != null && TypedExprControlFlow.alwaysAssignsThisField(body, field.name);
	}

	static function isNullConstant(expr:TypedExpr):Bool {
		return switch (unwrapMetaParen(expr).expr) {
			case TConst(TNull): true;
			case TCast(inner, null): isNullConstant(inner);
			case _: false;
		}
	}

	static function unwrapMetaParen(expr:TypedExpr):TypedExpr {
		var current = expr;
		var changed = true;
		while (changed && current != null) {
			changed = false;
			switch (current.expr) {
				case TMeta(_, inner) | TParenthesis(inner):
					current = inner;
					changed = true;
				case _:
			}
		}
		return current;
	}

	static inline function moduleName(module:String, pack:Array<String>, name:String):String {
		return module != null && module.length > 0 ? module : (pack == null || pack.length == 0 ? name : pack.join(".") + "." + name);
	}

	/**
		`-D reflaxe_rust_force_late_struct_rejection=<pack.Name>` (test only): the class's own scan reports a
		late struct rejection of it while inference still accepts it, so a test can drive the inference loop's
		second pass (no known program reaches it). Null when the define is absent or the class is not an
		accepted value struct in this pass, so the loop stops after the class is rejected.
	**/
	static function forcedLateRejection(inferredValueStructs:Null<Array<ClassType>>):Null<String> {
		var path = Context.definedValue("reflaxe_rust_force_late_struct_rejection");
		if (path == null || path == "" || inferredValueStructs == null)
			return null;
		for (classType in inferredValueStructs)
			if (typePath(classType.pack, classType.name) == path)
				return path;
		return null;
	}

	static inline function typePath(pack:Array<String>, name:String):String {
		return pack == null || pack.length == 0 ? name : pack.join(".") + "." + name;
	}

	static inline function compareStrings(left:String, right:String):Int {
		return left < right ? -1 : (left > right ? 1 : 0);
	}
}
