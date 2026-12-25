package reflaxe.rust.analyze;

import reflaxe.rust.analyze.GenericNeedAnalyzer.GenericNeedSeed;
import reflaxe.rust.analyze.RepresentationPlan.RustBoundaryKind;
import reflaxe.rust.analyze.RepresentationPlan.RustDecisionOrigin;
import reflaxe.rust.analyze.RepresentationPlan.RustEscapeFact;
import reflaxe.rust.analyze.RepresentationPlan.RustIdentityFact;
import reflaxe.rust.analyze.RepresentationPlan.RustMutationFact;
import reflaxe.rust.analyze.RepresentationPlan.RustNullabilityFact;
import reflaxe.rust.analyze.RepresentationPlan.RustRepresentationDecision;
import reflaxe.rust.analyze.RepresentationPlan.RustRepresentationFacts;
import reflaxe.rust.analyze.RepresentationPlan.RustRepresentationPlanner;
import reflaxe.rust.analyze.RepresentationPlan.RustRuntimeRequirementKind;
import reflaxe.rust.analyze.RepresentationPlan.RustSourceValueKind;
import reflaxe.rust.analyze.RepresentationPlan.RustSurfaceFact;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustRepresentationAnalysisSnapshot;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustRuntimeRequirementCoverage;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustSavedOwnedLocalArray;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustSavedRepresentationCrossing;
import reflaxe.rust.analyze.RepresentationAnalysisSnapshot.RustSavedValueStruct;

/** Counts of what `RepresentationUnitSummary.merge` combined, for `-D reflaxe_rust_representation_split_check`. **/
typedef RepresentationMergeStats = {
	var units:Int;
	var sharedDefinitions:Int;
	var comparedCopies:Int;
	var renumberedCrossings:Int;
	var skippedAnchoredCrossings:Int;
	var summedArrayCounts:Int;
	var skippedArrayBodies:Int;
}

/** A local array that `LocalArrayOwnershipAnalyzer` proved owned, before the program-wide key check. **/
typedef RepresentationOwnedArrayCandidate = {
	var key:String;
	var origin:RustDecisionOrigin;
	var name:String;
	var mutated:Bool;
	var movedOut:Bool;
	var group:String;
}

/**
	The owned-local-array findings of one method body. `body` is the field's name and source range: the
	instances of a `@:generic` class, and an abstract's implementation reached twice, share it.
**/
typedef RepresentationArrayBody = {
	var body:String;
	var candidates:Array<RepresentationOwnedArrayCandidate>;
	var declarationCounts:Map<String, Int>;
}

/**
	What one class, abstract implementation, or enum adds to the representation snapshot (incremental
	generation step 9a, haxe_rust-cddt).

	Why
	- Representation analysis walks every typed body of the program on every request. A compile-server
	  request after a one-line edit should only walk the edited unit and reuse what the others found.
	  That needs each unit's findings as a value of their own, and one rule that combines them into the
	  snapshot later phases read.

	What
	- The decisions, Dynamic crossings, runtime coverage, and owned-local-array findings (per method
	  body) found while scanning one unit, in the order the scan found them. A crossing saved for an
	  anchor (`addAnchoredCrossing`) keeps the key it is deduplicated by.
	- `definitions`: the same findings for each shared definition the unit's code reached. A default
	  argument, a constructor default, or a read-only static constant is analyzed when a caller uses it,
	  and its findings are filed under the module that declares it. Every unit that reaches it
	  records it, so the merged snapshot does not depend on which caller comes first.
	- Crossing action numbers start at 0 for every base key in each summary. `merge` numbers them again.

	How
	- `merge` combines summaries in compile order, the way one shared scan did:
	  - decisions and coverage are a union by canonical key, the first one winning;
	  - an anchored crossing is kept once per program, by its label and base key;
	  - action numbers are given again in merge order, counting per base key, so a unit's numbers
	    continue after the previous units' numbers;
	  - a definition is taken once, from the first unit that reached it; later copies must describe
	    the same findings, which the merge checks;
	  - a method body's owned-array findings come from the first unit that scanned that body (the
	    instances of a `@:generic` class share their bodies' source ranges); the declaration counts of
	    the bodies taken are summed before a key used by two declarations (inlined code) excludes its
	    group;
	  - the inferred value structs and the owned arrays add their planner decisions last.
	- A summary holds only immutable values built from strings and numbers, so a later step can keep it
	  between compile-server requests.
**/
class RepresentationUnitSummary {
	/** The unit (`class:` or `enum:` plus its module and path), or the definition's identity. **/
	public final key:String;

	public final decisions:Array<RustRepresentationDecision> = [];
	public final crossings:Array<RustSavedRepresentationCrossing> = [];
	public final coverage:Array<RustRuntimeRequirementCoverage> = [];
	public final arrayBodies:Array<RepresentationArrayBody> = [];
	public final definitions:Array<RepresentationUnitSummary> = [];

	/** The needs that conversions to Dynamic put on type parameters (`GenericNeedAnalyzer`), in scan order. **/
	public final genericNeedSeeds:Array<GenericNeedSeed> = [];

	/** The keys of the classes and interfaces that this unit converts a Dynamic value to (haxe_rust-j36d). **/ // dynamic-usage-guard: allow documentation names the converted value
	public final objectTargets:Array<String> = [];

	/** The paths of the enums whose bare type receives null in this unit (`EnumNullPolicy`). **/
	public final enumNullSeeds:Array<String> = [];

	/** The enum cases that are built with untyped values (`EnumCaseValues`). **/
	public final enumCaseSeeds:Array<String> = [];

	/** The dedupe key (label plus base key) of each anchored crossing, by its index in `crossings`. **/
	public final anchoredKeys:Map<Int, String> = [];

	/** Anchored crossings already saved by this scan (label plus base key). **/
	public final seenAnchoredCrossings:Map<String, Bool> = [];

	final enumCases:Map<String, Array<Int>> = [];
	final seenDecisions:Map<String, Bool> = [];
	final seenCoverage:Map<String, Bool> = [];
	final crossingCounts:Map<String, Int> = [];

	public function new(key:String) {
		this.key = key;
	}

	/** Saves the key of a class or interface that a Dynamic value is converted to. **/ // dynamic-usage-guard: allow documentation names the converted value
	public function addObjectTarget(classKey:String):Void {
		if (!objectTargets.contains(classKey))
			objectTargets.push(classKey);
	}

	/** Saves the path of an enum that must hold null. **/
	public function addEnumNullSeed(path:String):Void {
		if (!enumNullSeeds.contains(path))
			enumNullSeeds.push(path);
	}

	/** Saves an enum case that is built with untyped values. **/
	public function addEnumCaseSeed(seed:String):Void {
		var known = EnumCaseValues.byKey([seed]);
		for (key => indexes in known)
			if (!enumCases.exists(key)) {
				enumCases.set(key, indexes);
				enumCaseSeeds.push(seed);
			}
	}

	/** The untyped type arguments of a saved enum case, or null. **/
	public function enumCaseAt(key:String):Null<Array<Int>>
		return enumCases.get(key);

	/** Adds a decision once per canonical key, with the runtime coverage its requirements imply. **/
	public function addDecision(decision:Null<RustRepresentationDecision>):Void {
		if (decision == null)
			return;
		var key = decision.canonicalKey();
		if (seenDecisions.exists(key))
			return;
		seenDecisions.set(key, true);
		decisions.push(decision);
		for (reason in decision.runtimeRequirements()) {
			switch (reason) {
				case RustRuntimeRequirementKind.RuntimeDynamic:
					addCoverage(RustRuntimeRequirementCoverage.family(reason, "hxrt.dynamic"));
					if (decision.sourceKind == RustSourceValueKind.SourceDynamic)
						addCoverage(RustRuntimeRequirementCoverage.exact(reason, "Dynamic")); // dynamic-usage-guard: allow names the Haxe `Dynamic` module that a Dynamic-valued decision covers
				case RustRuntimeRequirementKind.RuntimeAnonymousObject:
					addCoverage(RustRuntimeRequirementCoverage.family(reason, "hxrt.anon"));
				case RustRuntimeRequirementKind.RuntimeHaxeArraySemantics:
					addCoverage(RustRuntimeRequirementCoverage.family(reason, "hxrt.array"));
				case RustRuntimeRequirementKind.RuntimeHaxeStringSemantics:
					addCoverage(RustRuntimeRequirementCoverage.family(reason, "hxrt.string"));
				case _:
			}
		}
	}

	public function addCoverage(value:RustRuntimeRequirementCoverage):Void {
		var key = value.canonicalKey();
		if (seenCoverage.exists(key))
			return;
		seenCoverage.set(key, true);
		coverage.push(value);
	}

	/** The next action number for a crossing with this base key in this summary. **/
	public function takeOrdinal(baseKey:String):Int {
		var ordinal = crossingCounts.exists(baseKey) ? crossingCounts.get(baseKey) : 0;
		crossingCounts.set(baseKey, ordinal + 1);
		return ordinal;
	}

	/** Saves a crossing for an anchor, once per dedupe key in this summary (`merge` dedupes across summaries). **/
	public function addAnchoredCrossing(crossing:RustSavedRepresentationCrossing, dedupeKey:String):Void {
		anchoredKeys.set(crossings.length, dedupeKey);
		crossings.push(crossing);
		seenAnchoredCrossings.set(dedupeKey, true);
	}

	/** Starts the owned-array findings of one method body. **/
	public function beginArrayBody(body:String):RepresentationArrayBody {
		var arrayBody:RepresentationArrayBody = {body: body, candidates: [], declarationCounts: []};
		arrayBodies.push(arrayBody);
		return arrayBody;
	}

	/**
		Builds the snapshot from summaries in compile order. `valueStructs` are the inferred value structs
		with their planner decisions, already built by the analyzer.
	**/
	public static function merge(summaries:Array<RepresentationUnitSummary>, valueStructs:Array<RustSavedValueStruct>,
			?stats:RepresentationMergeStats):RustRepresentationAnalysisSnapshot {
		if (stats != null)
			stats.units = summaries.length;
		var merged = new RepresentationUnitSummary("program");
		var nextOrdinal:Map<String, Int> = [];
		var anchoredSeen:Map<String, Bool> = [];
		var definitionByKey:Map<String, RepresentationUnitSummary> = [];
		var bodiesTaken:Map<String, Bool> = [];
		var candidates:Array<RepresentationOwnedArrayCandidate> = [];
		var declarationCounts:Map<String, Int> = [];

		function take(summary:RepresentationUnitSummary, isDefinition:Bool):Void {
			for (decision in summary.decisions)
				merged.addDecision(decision);
			for (value in summary.coverage)
				merged.addCoverage(value);
			// A summary numbers each base key's crossings 0, 1, 2... in the order it saves them; the merge
			// numbers the ones it keeps again in merge order, as one shared scan did.
			var expectedOrdinal:Map<String, Int> = [];
			for (index in 0...summary.crossings.length) {
				var crossing = summary.crossings[index];
				var expected = expectedOrdinal.exists(crossing.baseKey) ? expectedOrdinal.get(crossing.baseKey) : 0;
				if (crossing.ordinal != expected)
					throw 'Representation analysis saved crossing `${crossing.key}` of `${summary.key}` out of order (expected action $expected)';
				expectedOrdinal.set(crossing.baseKey, expected + 1);
				var anchored = summary.anchoredKeys.get(index);
				if (anchored != null) {
					if (anchoredSeen.exists(anchored)) {
						if (stats != null)
							stats.skippedAnchoredCrossings++;
						continue;
					}
					anchoredSeen.set(anchored, true);
				}
				var ordinal = nextOrdinal.exists(crossing.baseKey) ? nextOrdinal.get(crossing.baseKey) : 0;
				nextOrdinal.set(crossing.baseKey, ordinal + 1);
				if (ordinal != crossing.ordinal && stats != null)
					stats.renumberedCrossings++;
				merged.crossings.push(ordinal == crossing.ordinal ? crossing : RustSavedRepresentationCrossing.of(crossing.origin, crossing.decision,
					crossing.typeCheck, ordinal, crossing.boundaryOrigin, crossing.replayFamily));
			}
			for (seed in summary.genericNeedSeeds)
				merged.genericNeedSeeds.push(seed);
			for (target in summary.objectTargets)
				merged.addObjectTarget(target);
			for (path in summary.enumNullSeeds)
				merged.addEnumNullSeed(path);
			for (seed in summary.enumCaseSeeds)
				merged.addEnumCaseSeed(seed);
			// Owned arrays are collected only for method bodies a unit's own fields hold.
			if (isDefinition && summary.arrayBodies.length > 0)
				throw 'Representation analysis saved owned arrays for shared definition `${summary.key}`';
			for (arrayBody in summary.arrayBodies) {
				if (bodiesTaken.exists(arrayBody.body)) {
					if (stats != null)
						stats.skippedArrayBodies++;
					continue;
				}
				bodiesTaken.set(arrayBody.body, true);
				for (candidate in arrayBody.candidates)
					candidates.push(candidate);
				for (key => count in arrayBody.declarationCounts) {
					if (declarationCounts.exists(key) && stats != null)
						stats.summedArrayCounts++;
					declarationCounts.set(key, (declarationCounts.exists(key) ? declarationCounts.get(key) : 0) + count);
				}
			}
		}

		for (summary in summaries) {
			take(summary, false);
			for (definition in summary.definitions) {
				var first = definitionByKey.get(definition.key);
				if (first == null) {
					definitionByKey.set(definition.key, definition);
					take(definition, true);
					if (stats != null)
						stats.sharedDefinitions++;
				} else {
					if (stats != null)
						stats.comparedCopies++;
					var expected = first.describe();
					var actual = definition.describe();
					if (expected != actual)
						throw 'Representation analysis found different results for one shared definition from two units (`${summary.key}`): '
							+ firstDifferentLine(expected, actual);
				}
			}
		}

		for (valueStruct in valueStructs)
			merged.addDecision(valueStruct.decision);

		// A key shared by two declarations (inlined code) makes all of them ineligible; a comprehension group
		// shares one fate (haxe_rust-wmo1).
		var excludedGroups:Map<String, Bool> = [];
		for (candidate in candidates)
			if (declarationCounts.get(candidate.key) != 1)
				excludedGroups.set(candidate.group, true);
		var ownedArrays:Array<RustSavedOwnedLocalArray> = [];
		for (candidate in candidates) {
			if (excludedGroups.exists(candidate.group))
				continue;
			var facts = RustRepresentationFacts.of("owned-local-array:" + candidate.key, RustSourceValueKind.SourceArray, RustIdentityFact.IdentityNone,
				RustMutationFact.MutationOwned, RustEscapeFact.EscapeLocal, RustSurfaceFact.SurfacePortableHaxe, RustNullabilityFact.NonNullable,
				RustBoundaryKind.BoundaryLocal, candidate.origin);
			var decision = RustRepresentationPlanner.decide(facts);
			merged.addDecision(decision);
			ownedArrays.push(RustSavedOwnedLocalArray.of(candidate.origin, candidate.name, decision, candidate.mutated, candidate.movedOut));
		}

		// Each key is built once: a comparator that built both keys made a warm request on a large program
		// build them over a million times (haxe_rust-sz3l). The comparisons, and so the order, are the same.
		var keyed = [for (decision in merged.decisions) {key: decision.canonicalKey(), decision: decision}];
		keyed.sort((left, right) -> compare(left.key, right.key));
		var decisions = [for (entry in keyed) entry.decision];
		return RustRepresentationAnalysisSnapshot.of(decisions, merged.crossings, merged.coverage, ownedArrays, valueStructs,
			merged.genericNeedSeeds, merged.objectTargets, merged.enumNullSeeds, merged.enumCaseSeeds);
	}

	/** Every finding of this summary as text, in scan order, for comparing two copies of one definition. **/
	public function describe():String {
		var lines:Array<String> = [];
		for (decision in decisions)
			lines.push("decision " + describeDecision(decision));
		for (crossing in crossings)
			lines.push("crossing " + describeCrossing(crossing));
		for (value in coverage)
			lines.push("coverage " + value.canonicalKey());
		for (seed in genericNeedSeeds)
			lines.push(describeSeed(seed));
		for (target in objectTargets)
			lines.push("object-target " + target);
		for (path in enumNullSeeds)
			lines.push("enum-null " + path);
		for (seed in enumCaseSeeds)
			lines.push("enum-case " + seed);
		return lines.join("\n");
	}

	static function describeSeed(seed:GenericNeedSeed):String
		return "generic-need " + seed.parameter + " " + seed.needs + " " + seed.place + (seed.textOnly ? " text" : "");

	/**
		Everything this summary holds as text, its definitions included, for comparing a saved summary with a
		fresh scan (`AnalysisCache`, `-D reflaxe_rust_incremental_check`).
	**/
	public function describeFull():String {
		var lines = ["summary " + key, describe()];
		for (index in 0...crossings.length)
			if (anchoredKeys.exists(index))
				lines.push("anchored " + index + " " + StringTools.replace(anchoredKeys.get(index), "\u0000", "|"));
		for (arrayBody in arrayBodies) {
			lines.push("array-body " + StringTools.replace(arrayBody.body, "\u0000", "|"));
			for (candidate in arrayBody.candidates)
				lines.push("  candidate " + candidate.key + " " + candidate.name + " " + candidate.mutated + " " + candidate.movedOut + " "
					+ candidate.group);
			var counts = [for (key => count in arrayBody.declarationCounts) "  count " + key + " " + count];
			counts.sort(compare);
			lines = lines.concat(counts);
		}
		for (definition in definitions)
			lines.push(definition.describeFull());
		return lines.join("\n");
	}

	/** Every part of a snapshot as text, in the snapshot's canonical order. **/
	public static function describeSnapshot(snapshot:RustRepresentationAnalysisSnapshot):String {
		var lines:Array<String> = [];
		for (decision in snapshot.decisions())
			lines.push("decision " + describeDecision(decision));
		for (crossing in snapshot.crossings())
			lines.push("crossing " + describeCrossing(crossing));
		for (value in snapshot.coverage())
			lines.push("coverage " + value.canonicalKey());
		for (seed in snapshot.genericNeedSeeds())
			lines.push(describeSeed(seed));
		for (target in snapshot.objectTargets())
			lines.push("object-target " + target);
		for (path in snapshot.enumNullSeeds())
			lines.push("enum-null " + path);
		for (seed in snapshot.enumCaseSeeds())
			lines.push("enum-case " + seed);
		for (array in snapshot.ownedLocalArrays())
			lines.push("owned-array " + array.key + " " + array.mutated + " " + array.movedOut + " " + describeDecision(array.decision));
		for (valueStruct in snapshot.valueStructs())
			lines.push("value-struct " + valueStruct.classKey + " " + valueStruct.className + " " + describeDecision(valueStruct.decision));
		return lines.join("\n");
	}

	/** The first line where two descriptions differ, for an error message. **/
	public static function firstDifferentLine(expected:String, actual:String):String {
		var left = expected.split("\n");
		var right = actual.split("\n");
		var index = 0;
		while (index < left.length && index < right.length && left[index] == right[index])
			index++;
		var leftLine = index < left.length ? left[index] : "(end)";
		var rightLine = index < right.length ? right[index] : "(end)";
		return "line " + (index + 1) + ": expected `" + StringTools.replace(leftLine, "\u0000", "|") + "`, found `"
			+ StringTools.replace(rightLine, "\u0000", "|") + "`";
	}

	static function describeDecision(decision:RustRepresentationDecision):String {
		return [
			decision.canonicalKey(),
			Std.string(decision.sourceKind),
			Std.string(decision.identity),
			Std.string(decision.mutation),
			Std.string(decision.escape),
			Std.string(decision.surface),
			Std.string(decision.nullability),
			Std.string(decision.representation),
			Std.string(decision.nullEncoding),
			Std.string(decision.ownership),
			Std.string(decision.reuse),
			Std.string(decision.reason),
			[for (requirement in decision.runtimeRequirements()) Std.string(requirement)].join(","),
			[for (bound in decision.requiredBounds()) Std.string(bound)].join(","),
			decision.origin.modulePath
		].join(" ");
	}

	static function describeCrossing(crossing:RustSavedRepresentationCrossing):String {
		var boundary = crossing.boundaryOrigin;
		return crossing.key + " " + boundary.modulePath + ":" + boundary.sourceFile + ":" + boundary.startByte + "-" + boundary.endByte + " "
			+ crossing.typeCheck.canonicalKey() + " " + (crossing.replayFamily == null ? "-" : crossing.replayFamily.id) + " "
			+ describeDecision(crossing.decision);
	}

	static inline function compare(left:String, right:String):Int
		return left < right ? -1 : (left > right ? 1 : 0);
}
