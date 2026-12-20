package reflaxe.rust.macros;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import reflaxe.rust.CargoNameGrammar;
import reflaxe.rust.CargoNameGrammar.CargoNameOwner;
import reflaxe.rust.RustDiagnostic;
import reflaxe.rust.RustDiagnostic.RustDiagnosticId;

typedef RustCargoDep = {
	var name:String;
	var ?version:String;
	var ?features:Array<String>;
	var ?optional:Bool;
	var ?defaultFeatures:Bool;
	var ?path:String;
	var ?git:String;
	var ?branch:String;
	var ?tag:String;
	var ?rev:String;
	var ?packageName:String;
}

private typedef RustCargoDepState = {
	var dep:RustCargoDep;
	var positions:Map<String, Position>;
	var fallbackPosition:Position;
	var owner:String;
}

/**
 * Why
 * - Cargo dependencies declared on separate typed facades must converge on one deterministic
 *   generated manifest without allowing misspelled or internally contradictory fields.
 *
 * What
 * - Collects the closed structured `@:rustCargo` grammar and the explicitly experimental raw
 *   string form, then renders dependency lines for generated `Cargo.toml` files.
 *
 * How
 * - The structured boundary validates exact arity, known fields, literal types, non-empty values,
 *   Cargo source combinations, and cross-declaration conflicts before any TOML is emitted.
 * - Rendering makes the normalized dependency key explicit and always emits the authored package
 *   selector, so upstream `[lib].name` values cannot change the checked Rust crate namespace.
 * - Field positions are retained so an invalid merged dependency still points to authored Haxe.
 */
class CargoMetaRegistry {
	static var deps:Map<String, RustCargoDepState> = new Map();
	static var rawLines:Array<String> = [];

	static inline function compareStrings(a:String, b:String):Int {
		return a < b ? -1 : (a > b ? 1 : 0);
	}

	public static function reset():Void {
		deps = new Map();
		rawLines = [];
	}

	/** Start a new request from the compiler's post-elimination module list. **/
	public static function collectKept(types:Array<ModuleType>):Void {
		reset();
		collect(types);
	}

	public static function collect(types:Array<ModuleType>):Void {
		// Each key is built once: a comparator that builds both keys made one request build them
		// tens of thousands of times on a large program (haxe_rust-sz3l).
		var ordered = [for (type in types) {type: type, key: moduleTypeKey(type)}];
		ordered.sort((a, b) -> compareStrings(a.key, b.key));
		for (entry in ordered) {
			var t = entry.type;
			var owner = entry.key;
			switch (t) {
				// A Cargo dependency belongs to its owner: an owner that dead-code elimination removed
				// (see `DceLiveness.isLiveOwner`) must not add a crate the program never calls.
				case TClassDecl(clsRef):
					if (reflaxe.rust.analyze.DceLiveness.isLiveOwner(t))
						scanMeta(clsRef.get().meta, owner);
				case TEnumDecl(enRef):
					if (reflaxe.rust.analyze.DceLiveness.isLiveOwner(t))
						scanMeta(enRef.get().meta, owner);
				case TTypeDecl(tdRef):
					scanMeta(tdRef.get().meta, owner);
				case TAbstract(abRef):
					scanMeta(abRef.get().meta, owner);
			}
		}
		validateCollectedDependencies();
	}

	static function moduleTypeKey(type:ModuleType):String {
		return switch (type) {
			case TClassDecl(ref):
				var value = ref.get();
				"class:" + value.module + ":" + value.name;
			case TEnumDecl(ref):
				var value = ref.get();
				"enum:" + value.module + ":" + value.name;
			case TTypeDecl(ref):
				var value = ref.get();
				"typedef:" + value.module + ":" + value.name;
			case TAbstract(ref):
				var value = ref.get();
				"abstract:" + value.module + ":" + value.name;
		}
	}

	public static function renderDependencyLines():String {
		var lines:Array<String> = [];

		var names = [for (k in deps.keys()) k];
		names.sort((a, b) -> compareStrings(a, b));
		for (name in names) {
			var state = deps.get(name);
			if (state == null)
				continue;
			validateDependency(state);
			lines.push(renderDep(state.dep));
		}

		if (rawLines.length > 0) {
			var raw = rawLines.copy();
			raw.sort((a, b) -> compareStrings(a, b));
			for (line in raw) {
				var trimmed = StringTools.trim(line);
				if (trimmed.length == 0)
					continue;
				lines.push(trimmed);
			}
		}

		if (lines.length == 0)
			return "";
		return lines.join("\n") + "\n";
	}

	/**
		Returns structured dependency keys for project-level collision checks.

		Why / What / How
		- A local support crate cannot share Cargo identity with an application dependency.
		- The registry already owns the validated structured names.
		- This accessor returns a sorted copy and does not expose mutable registry state.
	**/
	public static function dependencyNames():Array<String> {
		var names = [for (name in deps.keys()) name];
		names.sort(compareStrings);
		return names;
	}

	/**
		Reports whether opaque Cargo text prevents complete collision checks.

		Why / What / How
		- Raw dependency lines can hide a support-crate name from the structured planner.
		- Publication must reject that mixed authority before it writes output.
		- The result exposes only presence and never returns the raw text.
	**/
	public static function hasRawDependencyLines():Bool {
		return rawLines.length > 0;
	}

	static function scanMeta(meta:haxe.macro.Type.MetaAccess, owner:String):Void {
		var entries = meta.get();
		entries.sort((a, b) -> {
			var aInfo = Context.getPosInfos(a.pos);
			var bInfo = Context.getPosInfos(b.pos);
			return aInfo.min != bInfo.min ? aInfo.min - bInfo.min : aInfo.max - bInfo.max;
		});
		for (entry in entries) {
			if (entry.name != ":rustCargo")
				continue;

			if (entry.params == null || entry.params.length != 1) {
				RustDiagnostic.error(RustDiagnosticId.MetadataArity, "`@:rustCargo` requires a single parameter.", entry.pos);
				continue;
			}

			addFromExpr(entry.params[0], entry.params[0].pos, owner);
		}
	}

	static function addFromExpr(e:Expr, pos:Position, owner:String):Void {
		var raw = readConstString(e);
		if (raw != null) {
			rawLines.push(raw);
			return;
		}

		var fields = readObjectFields(e);
		if (fields == null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue, "`@:rustCargo` must be a compile-time constant string or object.", pos);
			return;
		}

		var name = readOptionalStringField(fields, "name");
		if (name == null || StringTools.trim(name).length == 0) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue, "`@:rustCargo` object form must include a non-empty `name` field.", fieldPosition(fields, "name", pos));
			return;
		}
		if (hasControlCharacters(name)) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` field `name` must not contain control characters.", fieldPosition(fields, "name", pos));
		}
		if (!CargoNameGrammar.isValid(name)) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` field `name` must be a valid Cargo package name: 1 to 64 lowercase ASCII characters, with a letter first and a letter or digit last.",
				fieldPosition(fields, "name", pos));
		}
		if (!CargoNameGrammar.isValidDependencyKey(name)) {
			RustDiagnostic.error(RustDiagnosticId.CargoDependencyKey,
				"`@:rustCargo` field `name` must normalize to a lowercase Rust identifier that is not a Rust keyword or compiler-owned crate root.",
				fieldPosition(fields, "name", pos));
		}

		var dep:RustCargoDep = {
			name: name
		};

		dep.version = readOptionalNonEmptyStringField(fields, "version");
		dep.path = readOptionalNonEmptyStringField(fields, "path");
		dep.git = readOptionalNonEmptyStringField(fields, "git");
		dep.branch = readOptionalNonEmptyStringField(fields, "branch");
		dep.tag = readOptionalNonEmptyStringField(fields, "tag");
		dep.rev = readOptionalNonEmptyStringField(fields, "rev");
		dep.packageName = readOptionalNonEmptyStringField(fields, "package");
		if (dep.packageName != null && !CargoNameGrammar.isValid(dep.packageName)) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` field `package` must be a valid Cargo package name: 1 to 64 lowercase ASCII characters, with a letter first and a letter or digit last.",
				fieldPosition(fields, "package", pos));
		}
		dep.optional = readOptionalBoolField(fields, "optional");
		dep.defaultFeatures = readOptionalBoolField(fields, "defaultFeatures");
		dep.features = readOptionalStringArrayField(fields, "features");

		var positions:Map<String, Position> = new Map();
		for (field in fields.keys()) {
			var value = fields.get(field);
			if (value != null)
				positions.set(field, value.pos);
		}
		addOrMerge(dep, positions, pos, owner);
	}

	static function unwrapExpr(e:Expr):Expr {
		return switch (e.expr) {
			case EParenthesis(inner): unwrapExpr(inner);
			case EMeta(_, inner): unwrapExpr(inner);
			case _: e;
		}
	}

	static function readConstString(e:Expr):Null<String> {
		return switch (unwrapExpr(e).expr) {
			case EConst(CString(s, _)): s;
			case _: null;
		};
	}

	static function readConstBool(e:Expr):Null<Bool> {
		return switch (unwrapExpr(e).expr) {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _: null;
		};
	}

	static function readObjectFields(e:Expr):Null<Map<String, Expr>> {
		return switch (unwrapExpr(e).expr) {
			case EObjectDecl(entries):
				var out:Map<String, Expr> = new Map();
				for (entry in entries) {
					if (!isSupportedField(entry.field)) {
						RustDiagnostic.error(RustDiagnosticId.MetadataValue,
							"`@:rustCargo` object form has unknown field `" + entry.field + "`.", entry.expr.pos);
					}
					if (out.exists(entry.field)) {
						RustDiagnostic.error(RustDiagnosticId.MetadataValue,
							"`@:rustCargo` field `" + entry.field + "` can only be declared once.", entry.expr.pos);
					}
					out.set(entry.field, entry.expr);
				}
				out;
			case _:
				null;
		}
	}

	static function isSupportedField(field:String):Bool {
		return switch (field) {
			case "name" | "version" | "features" | "optional" | "defaultFeatures" | "path" | "git" | "branch" | "tag" | "rev" | "package": true;
			case _: false;
		}
	}

	static function fieldPosition(fields:Map<String, Expr>, field:String, fallback:Position):Position {
		var value = fields.get(field);
		return value != null ? value.pos : fallback;
	}

	static function readOptionalField(fields:Map<String, Expr>, field:String):Null<Expr> {
		return fields.exists(field) ? fields.get(field) : null;
	}

	static function readOptionalStringField(fields:Map<String, Expr>, field:String):Null<String> {
		var value = readOptionalField(fields, field);
		if (value == null)
			return null;
		var s = readConstString(value);
		if (s == null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue, "`@:rustCargo` field `" + field + "` must be a string.", value.pos);
		}
		return s;
	}

	static function readOptionalNonEmptyStringField(fields:Map<String, Expr>, field:String):Null<String> {
		var value = readOptionalField(fields, field);
		var result = readOptionalStringField(fields, field);
		if (result != null && StringTools.trim(result).length == 0 && value != null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue, "`@:rustCargo` field `" + field + "` must not be empty.", value.pos);
		}
		if (result != null && hasControlCharacters(result) && value != null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` field `" + field + "` must not contain control characters.", value.pos);
		}
		return result;
	}

	static function hasControlCharacters(value:String):Bool {
		for (index in 0...value.length) {
			var code = StringTools.fastCodeAt(value, index);
			if (code < 32 || code == 127)
				return true;
		}
		return false;
	}

	static function readOptionalBoolField(fields:Map<String, Expr>, field:String):Null<Bool> {
		var value = readOptionalField(fields, field);
		if (value == null)
			return null;
		var b = readConstBool(value);
		if (b == null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue, "`@:rustCargo` field `" + field + "` must be a bool literal.", value.pos);
		}
		return b;
	}

	static function readOptionalStringArrayField(fields:Map<String, Expr>, field:String):Null<Array<String>> {
		var value = readOptionalField(fields, field);
		if (value == null)
			return null;

		return switch (unwrapExpr(value).expr) {
			case EArrayDecl(items):
				var out:Array<String> = [];
				for (item in items) {
					var s = readConstString(item);
					if (s == null) {
						RustDiagnostic.error(RustDiagnosticId.MetadataValue,
							"`@:rustCargo` field `" + field + "` must contain only strings.", item.pos);
						return null;
					}
					if (StringTools.trim(s).length == 0) {
						RustDiagnostic.error(RustDiagnosticId.MetadataValue,
							"`@:rustCargo` field `" + field + "` must not contain an empty string.", item.pos);
					}
					if (hasControlCharacters(s)) {
						RustDiagnostic.error(RustDiagnosticId.MetadataValue,
							"`@:rustCargo` field `" + field + "` must not contain control characters.", item.pos);
					}
					out.push(s);
				}
				out;
			case _:
				RustDiagnostic.error(RustDiagnosticId.MetadataValue,
					"`@:rustCargo` field `" + field + "` must be an array of strings.", value.pos);
				null;
		};
	}

	static function addOrMerge(dep:RustCargoDep, positions:Map<String, Position>, fallbackPosition:Position, owner:String):Void {
		var existing = deps.get(dep.name);
		if (existing == null) {
			deps.set(dep.name, {dep: dep, positions: positions, fallbackPosition: fallbackPosition, owner: owner});
			return;
		}

		// Merge fields conservatively (prefer "union" semantics for features).
		var merged:RustCargoDep = {name: dep.name};

		merged.version = mergeStringField(existing.dep.version, dep.version, "version", dep.name,
			incomingPosition(positions, "version", fallbackPosition));
		merged.path = mergeStringField(existing.dep.path, dep.path, "path", dep.name,
			incomingPosition(positions, "path", fallbackPosition));
		merged.git = mergeStringField(existing.dep.git, dep.git, "git", dep.name,
			incomingPosition(positions, "git", fallbackPosition));
		merged.branch = mergeStringField(existing.dep.branch, dep.branch, "branch", dep.name,
			incomingPosition(positions, "branch", fallbackPosition));
		merged.tag = mergeStringField(existing.dep.tag, dep.tag, "tag", dep.name,
			incomingPosition(positions, "tag", fallbackPosition));
		merged.rev = mergeStringField(existing.dep.rev, dep.rev, "rev", dep.name,
			incomingPosition(positions, "rev", fallbackPosition));
		merged.packageName = mergeStringField(existing.dep.packageName, dep.packageName, "package", dep.name,
			incomingPosition(positions, "package", fallbackPosition));

		merged.optional = mergeBoolField(existing.dep.optional, dep.optional, "optional", dep.name,
			incomingPosition(positions, "optional", fallbackPosition));

		merged.defaultFeatures = mergeBoolField(existing.dep.defaultFeatures, dep.defaultFeatures, "defaultFeatures", dep.name,
			incomingPosition(positions, "defaultFeatures", fallbackPosition));

		var features:Array<String> = [];
		if (existing.dep.features != null)
			features = features.concat(existing.dep.features);
		if (dep.features != null)
			features = features.concat(dep.features);
		if (features.length > 0) {
			var seen = new Map<String, Bool>();
			var unique:Array<String> = [];
			for (f in features) {
				if (seen.exists(f))
					continue;
				seen.set(f, true);
				unique.push(f);
			}
			unique.sort((a, b) -> compareStrings(a, b));
			merged.features = unique;
		}

		for (field in positions.keys()) {
			var fieldPos = positions.get(field);
			if (fieldPos != null)
				existing.positions.set(field, fieldPos);
		}
		existing.dep = merged;
		existing.fallbackPosition = fallbackPosition;
		deps.set(dep.name, existing);
	}

	/**
		Validates the complete structured dependency set before project publication.

		Why
		- Cargo converts `-` to `_` when a dependency key becomes a Rust crate identifier.
		- Exact-name map keys therefore miss collisions such as `foo-bar` and `foo_bar`.

		What
		- Validates each merged dependency and rejects a second authored name for one Rust identity.

		How
		- Sorts authored names before comparison so source and discovery order cannot change the result.
		- Reports both typed declaration owners and points the diagnostic at the second canonical owner.
	**/
	static function validateCollectedDependencies():Void {
		var names = [for (name in deps.keys()) name];
		names.sort(compareStrings);
		var owners:Array<CargoNameOwner> = [];
		for (name in names) {
			var state = deps.get(name);
			if (state == null)
				continue;
			validateDependency(state);
			owners.push({name: name, owner: state.owner});
		}
		var conflict = CargoNameGrammar.firstCrateIdentityConflict(owners);
		if (conflict != null) {
			var second = deps.get(conflict.second.name);
			if (second == null)
				throw "missing structured Cargo dependency after identity planning";
			RustDiagnostic.error(RustDiagnosticId.CargoCrateIdentityConflict,
				"Structured `@:rustCargo` dependencies `" + conflict.first.name + "` on `" + conflict.first.owner
				+ "` and `" + conflict.second.name + "` on `" + conflict.second.owner
				+ "` resolve to the same Rust crate identity `" + conflict.identity + "`.", positionFor(second, "name"));
		}
	}

	static function incomingPosition(positions:Map<String, Position>, field:String, fallback:Position):Position {
		var pos = positions.get(field);
		return pos != null ? pos : fallback;
	}

	/**
	 * Why: Compatible fields can be split across declarations, so source-combination validation must
	 * run only after the complete dependency has been merged.
	 * What: Enforces Cargo's closed source grammar before TOML rendering.
	 * How: `version` may accompany `path` or `git`; `path` and `git` exclude each other; and at most
	 * one Git selector is accepted, only when `git` is present.
	 */
	static function validateDependency(state:RustCargoDepState):Void {
		var dep = state.dep;
		if (dep.version == null && dep.path == null && dep.git == null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` object form requires one of `version`, `path`, or `git`.", positionFor(state, "name"));
		}
		if (dep.path != null && dep.git != null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` fields `path` and `git` cannot be combined.", positionFor(state, "git"));
		}

		var selectors:Array<String> = [];
		if (dep.branch != null)
			selectors.push("branch");
		if (dep.tag != null)
			selectors.push("tag");
		if (dep.rev != null)
			selectors.push("rev");
		if (selectors.length > 1) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` accepts only one of `branch`, `tag`, or `rev`.", positionFor(state, selectors[1]));
		}
		if (selectors.length == 1 && dep.git == null) {
			RustDiagnostic.error(RustDiagnosticId.MetadataValue,
				"`@:rustCargo` field `" + selectors[0] + "` requires `git`.", positionFor(state, selectors[0]));
		}
	}

	static function positionFor(state:RustCargoDepState, field:String):Position {
		var pos = state.positions.get(field);
		return pos != null ? pos : state.fallbackPosition;
	}

	static function mergeStringField(existing:Null<String>, incoming:Null<String>, field:String, name:String, pos:Position):Null<String> {
		if (existing == null || existing.length == 0)
			return incoming;
		if (incoming == null || incoming.length == 0)
			return existing;
		if (existing != incoming) {
			RustDiagnostic.error(RustDiagnosticId.CargoDependencyConflict,
				"Conflicting `@:rustCargo` " + field + " for dependency `" + name + "`: `" + existing + "` vs `" + incoming + "`.", pos);
		}
		return existing;
	}

	static function mergeBoolField(existing:Null<Bool>, incoming:Null<Bool>, field:String, name:String, pos:Position):Null<Bool> {
		if (existing == null)
			return incoming;
		if (incoming == null)
			return existing;
		if (existing != incoming) {
			RustDiagnostic.error(RustDiagnosticId.CargoDependencyConflict,
				"Conflicting `@:rustCargo` " + field + " for dependency `" + name + "`.", pos);
		}
		return existing;
	}

	static function renderDep(dep:RustCargoDep):String {
		var features = dep.features != null ? dep.features : [];
		var optional = dep.optional == true;
		var defaultFeatures = dep.defaultFeatures;

		var fields:Array<String> = [];
		var packageName = dep.packageName != null && dep.packageName.length > 0 ? dep.packageName : dep.name;
		fields.push("package = " + tomlString(packageName));
		if (dep.version != null && dep.version.length > 0)
			fields.push("version = " + tomlString(dep.version));
		if (dep.path != null && dep.path.length > 0)
			fields.push("path = " + tomlString(dep.path));
		if (dep.git != null && dep.git.length > 0)
			fields.push("git = " + tomlString(dep.git));
		if (dep.branch != null && dep.branch.length > 0)
			fields.push("branch = " + tomlString(dep.branch));
		if (dep.tag != null && dep.tag.length > 0)
			fields.push("tag = " + tomlString(dep.tag));
		if (dep.rev != null && dep.rev.length > 0)
			fields.push("rev = " + tomlString(dep.rev));
		if (features.length > 0) {
			var quoted = [for (f in features) tomlString(f)];
			fields.push("features = [" + quoted.join(", ") + "]");
		}

		if (defaultFeatures != null && defaultFeatures == false) {
			fields.push("default-features = false");
		}

		if (optional) {
			fields.push("optional = true");
		}

		return CargoNameGrammar.crateIdentity(dep.name) + " = { " + fields.join(", ") + " }";
	}

	static function tomlString(value:String):String {
		return '"' + value.split("\\").join("\\\\").split("\"").join("\\\"") + '"';
	}
}
#end
