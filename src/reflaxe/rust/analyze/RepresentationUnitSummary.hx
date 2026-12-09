package reflaxe.rust.analyze;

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
	var summedArrayCounts:Int;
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
	What one class, abstract implementation, or enum adds to the representation snapshot (incremental
	generation step 9a, haxe_rust-cddt).

	Why
	- Representation analysis walks every typed body of the program on every request. A compile-server
	  request after a one-line edit should only walk the edited unit and reuse what the others found.
	  That needs each unit's findings as a value of their own, and one rule that combines them into the
	  snapshot later phases read.

	What
	- The decisions, Dynamic crossings, runtime coverage, and owned-local-array candidates found while
	  scanning one unit, in the order the scan found them.
	- `definitions`: the same findings for each shared definition the unit's code reached. A default
	  argument, a constructor default, or a read-only static constant is analyzed when a caller uses it,
	  and its findings are filed under the module that declares it. Every unit that reaches it
	  records it, so the merged snapshot does not depend on which caller comes first.
	- Crossing action numbers start at 0 for every base key in each summary. `merge` renumbers them.

	How
	- `merge` combines summaries in compile order, the way one shared scan did:
	  - decisions and coverage are a union by canonical key, the first one winning;
	  - for each base key, a unit's crossing numbers continue after the previous units' numbers;
	  - a definition is taken once, from the first unit that reached it; later copies must describe
	    the same findings, which the merge checks;
	  - owned-array declaration counts are summed before a key used by two declarations (inlined code)
	    excludes its group;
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
	public final ownedArrayCandidates:Array<RepresentationOwnedArrayCandidate> = [];
	public final arrayDeclarationCounts:Map<String, Int> = [];
	public final definitions:Array<RepresentationUnitSummary> = [];

	/** Anchored crossings already saved by this scan (label plus base key). **/
	public final seenAnchoredCrossings:Map<String, Bool> = [];

	final seenDecisions:Map<String, Bool> = [];
	final seenCoverage:Map<String, Bool> = [];
	final crossingCounts:Map<String, Int> = [];

	public function new(key:String) {
		this.key = key;
	}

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

	public function countArrayDeclaration(key:String):Void {
		arrayDeclarationCounts.set(key, (arrayDeclarationCounts.exists(key) ? arrayDeclarationCounts.get(key) : 0) + 1);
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
		var offsets:Map<String, Int> = [];
		var definitionByKey:Map<String, RepresentationUnitSummary> = [];
		var candidates:Array<RepresentationOwnedArrayCandidate> = [];
		var declarationCounts:Map<String, Int> = [];

		function take(summary:RepresentationUnitSummary):Void {
			for (decision in summary.decisions)
				merged.addDecision(decision);
			for (value in summary.coverage)
				merged.addCoverage(value);
			for (crossing in summary.crossings) {
				var offset = offsets.exists(crossing.baseKey) ? offsets.get(crossing.baseKey) : 0;
				if (offset != 0 && stats != null)
					stats.renumberedCrossings++;
				merged.crossings.push(offset == 0 ? crossing : RustSavedRepresentationCrossing.of(crossing.origin, crossing.decision, crossing.typeCheck,
					offset + crossing.ordinal, crossing.boundaryOrigin, crossing.replayFamily));
			}
			for (baseKey => count in summary.crossingCounts)
				offsets.set(baseKey, (offsets.exists(baseKey) ? offsets.get(baseKey) : 0) + count);
		}

		for (summary in summaries) {
			take(summary);
			for (definition in summary.definitions) {
				var first = definitionByKey.get(definition.key);
				if (first == null) {
					definitionByKey.set(definition.key, definition);
					take(definition);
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
			for (candidate in summary.ownedArrayCandidates)
				candidates.push(candidate);
			for (key => count in summary.arrayDeclarationCounts) {
				if (declarationCounts.exists(key) && stats != null)
					stats.summedArrayCounts++;
				declarationCounts.set(key, (declarationCounts.exists(key) ? declarationCounts.get(key) : 0) + count);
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

		var decisions = merged.decisions.copy();
		decisions.sort((left, right) -> compare(left.canonicalKey(), right.canonicalKey()));
		return RustRepresentationAnalysisSnapshot.of(decisions, merged.crossings, merged.coverage, ownedArrays, valueStructs);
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
