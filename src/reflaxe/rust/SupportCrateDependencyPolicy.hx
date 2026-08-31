package reflaxe.rust;

#if macro
import eval.luv.File as LuvFile;
import eval.luv.File.FileMode;
import eval.luv.File.FileSync;
import eval.luv.Result;
import haxe.DynamicAccess;
import haxe.Exception;
import haxe.Json;
import haxe.crypto.Sha256;
import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import reflaxe.rust.SupportCrateRequestPlan.SupportCrateRegistryDependency;
import reflaxe.rust.SupportCratePlan.SupportCratePlan;

/** Stable failure from the package-owned support dependency policy. */
final class SupportCrateDependencyPlanningFailure extends Exception {}

/**
	One immutable file from a governed support dependency.

	Why / What / How
	- Package files must not be reopened after the policy accepts their bytes.
	- This value binds one safe relative path, a reviewed digest, and a copied byte buffer.
	- Construction and access both copy the buffer, so later phases cannot change the decision.
**/
final class SupportCrateGovernedFile {
	public final relativePath:String;
	public final sha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
	final byteValues:Bytes;

	public function new(relativePath:String, bytes:Bytes,
		sha256:String) { // numeric-suffix-guard: allow-standard-encoding (SHA-256)
		this.relativePath = relativePath;
		this.byteValues = bytes.sub(0, bytes.length);
		this.sha256 = sha256;
	}

	public function bytes():Bytes {
		return byteValues.sub(0, byteValues.length);
	}
}

/**
	One exact package version and feature envelope admitted for offline publication.

	Why / What / How
	- A registry package name alone does not close source, features, or native build authority.
	- This value groups the exact accepted request tuple with its reviewed files and license.
	- The compiler emits a new dependency-free Cargo manifest and copies only these bytes.
**/
final class SupportCrateGovernedPackage {
	public final name:String;
	public final version:String;
	public final requestVersion:String;
	public final defaultFeatures:Bool;
	public final license:String;
	public final relativeRoot:String;
	final featureValues:Array<String>;
	final fileValues:Array<SupportCrateGovernedFile>;

	public function new(name:String, version:String, requestVersion:String, defaultFeatures:Bool,
		features:Array<String>, license:String, relativeRoot:String, files:Array<SupportCrateGovernedFile>) {
		this.name = name;
		this.version = version;
		this.requestVersion = requestVersion;
		this.defaultFeatures = defaultFeatures;
		this.featureValues = features.copy();
		this.license = license;
		this.relativeRoot = relativeRoot;
		this.fileValues = files.copy();
	}

	public function features():Array<String> {
		return featureValues.copy();
	}

	public function files():Array<SupportCrateGovernedFile> {
		return fileValues.copy();
	}

	public function matches(request:SupportCrateRegistryDependency):Bool {
		if (request == null || request.name != name || request.version != requestVersion
			|| request.defaultFeatures != defaultFeatures)
			return false;
		var requestedFeatures = request.features();
		if (requestedFeatures.length != featureValues.length)
			return false;
		for (index in 0...featureValues.length)
			if (requestedFeatures[index] != featureValues[index])
				return false;
		return true;
	}

	public function outputRoot():String {
		return "support-dependencies/" + name + "-" + version;
	}
}

/**
	Immutable request-local selection from the package-owned dependency policy.

	Why / What / How
	- Registry resolution can execute build scripts or load source absent from the admitted bundle.
	- This plan contains only exact requested packages whose complete shipped bytes match the policy.
	- The emitter consumes copied bytes and compiler-rendered manifests; it never reopens package files.
**/
final class SupportCrateDependencyPlan {
	final packageValues:Array<SupportCrateGovernedPackage>;

	public function new(packages:Array<SupportCrateGovernedPackage>) {
		this.packageValues = packages.copy();
	}

	public static function empty():SupportCrateDependencyPlan {
		return new SupportCrateDependencyPlan([]);
	}

	public function packages():Array<SupportCrateGovernedPackage> {
		return packageValues.copy();
	}

	public function packageFor(request:SupportCrateRegistryDependency):SupportCrateGovernedPackage {
		for (candidate in packageValues)
			if (candidate.matches(request))
				return candidate;
		throw new SupportCrateDependencyPlanningFailure("A support dependency was absent from its validated request-local policy.");
	}
}

private typedef RawGovernedFile = {
	var path:String;
	var size:Int;
	var sha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
}

private typedef RawGovernedPackage = {
	var name:String;
	var version:String;
	var requestVersion:String;
	var defaultFeatures:Bool;
	var features:Array<String>;
	var license:String;
	var relativeRoot:String;
	var files:Array<RawGovernedFile>;
}

/**
	Loads and applies the package-owned support dependency allowlist.

	Why
	- An exact registry version is not a closed execution input: Cargo can still resolve package
	  source, transitive dependencies, build scripts, proc macros, and native-link directives.

	What
	- Parses one shipped JSON policy into concrete Haxe records.
	- Admits only an exact name, version, default-feature flag, and ordered feature list.
	- Copies every listed regular file after exact size and SHA-256 checks.

	How
	- JSON is unavoidable at this package-data boundary. Every value is validated immediately and no
	  `Dynamic` value leaves the parser.
	- Physical paths must remain below the reviewed package directory. Symlinks and non-regular files
	  are rejected before bytes enter the immutable request-local plan.
	- The compiler renders the dependency Cargo manifest itself, so build scripts, proc-macro targets,
	  links keys, and unlisted dependency edges cannot be introduced by package data.
**/
final class SupportCrateDependencyPolicy {
	static inline final POLICY_RELATIVE_PATH = "native/support-crate-admission/darwin-arm64/support-dependency-policy.json";
	static inline final MAX_POLICY_BYTES = 128 * 1024;
	static inline final MAX_FILE_BYTES = 2 * 1024 * 1024;

	public static function plan(packageRoot:Null<String>, supportPlan:SupportCratePlan):SupportCrateDependencyPlan {
		var requested:Array<SupportCrateRegistryDependency> = [];
		for (entry in supportPlan.entries())
			for (dependency in entry.request.dependencies())
				if (!containsRequest(requested, dependency))
					requested.push(dependency);
		if (requested.length == 0)
			return SupportCrateDependencyPlan.empty();
		if (packageRoot == null)
			fail("The loaded compiler package cannot locate its support dependency policy.");

		var root = canonicalDirectory(packageRoot);
		var policyPath = Path.join([root, POLICY_RELATIVE_PATH]);
		var policyBytes = readRegularFile(policyPath, root, MAX_POLICY_BYTES,
			"The support dependency policy is unavailable or invalid.");
		var policyObject = parseObject(policyBytes.toString(), "support dependency policy");
		requireKeys(policyObject, ["packages", "schemaVersion"], "support dependency policy");
		if (integerValue(policyObject.get("schemaVersion"), "support dependency policy schemaVersion") != 1)
			fail("The support dependency policy schema version is unsupported.");
		var rawPackages = arrayValue(policyObject.get("packages"), "support dependency packages");
		var definitions:Array<RawGovernedPackage> = [];
		var definitionNames:Map<String, Bool> = [];
		for (rawPackage in rawPackages)
		{
			var definition = parsePackage(rawPackage);
			if (definitionNames.exists(definition.name))
				fail("The support dependency policy contains a duplicate package.");
			definitionNames.set(definition.name, true);
			definitions.push(definition);
		}
		definitions.sort((left, right) -> compareText(left.name, right.name));

		var selected:Array<SupportCrateGovernedPackage> = [];
		requested.sort((left, right) -> compareText(left.name, right.name));
		for (request in requested) {
			var definition:Null<RawGovernedPackage> = null;
			for (candidate in definitions) {
				if (matchesRaw(candidate, request)) {
					definition = candidate;
					break;
				}
			}
			if (definition == null)
				fail("Support dependency `" + request.name + "` with its requested version and features is not package-governed.");
			var sourceRoot = Path.join([Path.directory(policyPath), definition.relativeRoot]);
			var files:Array<SupportCrateGovernedFile> = [];
			for (file in definition.files) {
				var bytes = readRegularFile(Path.join([sourceRoot, file.path]), sourceRoot, MAX_FILE_BYTES,
					"A governed support dependency file is unavailable or invalid.");
				if (bytes.length != file.size || Sha256.make(bytes).toHex() != file.sha256)
					fail("A governed support dependency file differs from the package-owned policy.");
				files.push(new SupportCrateGovernedFile(file.path, bytes, file.sha256));
			}
			selected.push(new SupportCrateGovernedPackage(definition.name, definition.version,
				definition.requestVersion, definition.defaultFeatures, definition.features, definition.license,
				definition.relativeRoot, files));
		}
		return new SupportCrateDependencyPlan(selected);
	}

	static function parsePackage(value:Dynamic):RawGovernedPackage {
		var object = objectValue(value, "support dependency package");
		requireKeys(object, ["defaultFeatures", "features", "files", "license", "name", "relativeRoot", "requestVersion", "version"],
			"support dependency package");
		var name = stringValue(object.get("name"), "support dependency package name");
		var version = stringValue(object.get("version"), "support dependency package version");
		var requestVersion = stringValue(object.get("requestVersion"), "support dependency request version");
		var relativeRoot = safeRelativePath(stringValue(object.get("relativeRoot"), "support dependency relativeRoot"));
		if (!CargoNameGrammar.isValid(name) || !~/^[0-9]+\.[0-9]+\.[0-9]+$/.match(version)
			|| requestVersion != "=" + version || relativeRoot != "support-dependencies/" + name + "-" + version)
			fail("A support dependency package identity is not canonical.");
		var features = stringArray(object.get("features"), "support dependency features");
		features.sort(compareText);
		var files:Array<RawGovernedFile> = [];
		var seenFiles:Map<String, Bool> = [];
		for (rawFile in arrayValue(object.get("files"), "support dependency files")) {
			var fileObject = objectValue(rawFile, "support dependency file");
			requireKeys(fileObject, ["path", "sha256", "size"], "support dependency file");
			var path = safeRelativePath(stringValue(fileObject.get("path"), "support dependency file path"));
			var size = integerValue(fileObject.get("size"), "support dependency file size");
			var digest = stringValue(fileObject.get("sha256"), "support dependency file sha256");
			if (path == "Cargo.toml" || size < 0 || size > MAX_FILE_BYTES || !~/^[0-9a-f]{64}$/.match(digest)
				|| seenFiles.exists(path))
				fail("A support dependency file record is not canonical.");
			seenFiles.set(path, true);
			files.push({path: path, size: size, sha256: digest});
		}
		if (!seenFiles.exists("src/lib.rs"))
			fail("A governed support dependency has no library root.");
		files.sort((left, right) -> compareText(left.path, right.path));
		var license = stringValue(object.get("license"), "support dependency license");
		if (license.length == 0 || license.length > 128 || ~/[^A-Za-z0-9.()+\- \/]/.match(license))
			fail("A support dependency license expression is not safe Cargo text.");
		return {
			name: name,
			version: version,
			requestVersion: requestVersion,
			defaultFeatures: boolValue(object.get("defaultFeatures"), "support dependency defaultFeatures"),
			features: features,
			license: license,
			relativeRoot: relativeRoot,
			files: files
		};
	}

	static function matchesRaw(candidate:RawGovernedPackage, request:SupportCrateRegistryDependency):Bool {
		if (candidate.name != request.name || candidate.requestVersion != request.version
			|| candidate.defaultFeatures != request.defaultFeatures)
			return false;
		var features = request.features();
		features.sort(compareText);
		if (features.length != candidate.features.length)
			return false;
		for (index in 0...features.length)
			if (features[index] != candidate.features[index])
				return false;
		return true;
	}

	static function containsRequest(values:Array<SupportCrateRegistryDependency>, request:SupportCrateRegistryDependency):Bool {
		for (existing in values)
			if (existing.equals(request))
				return true;
		return false;
	}

	static function readRegularFile(path:String, boundaryRoot:String, maximum:Int, detail:String):Bytes {
		var canonicalBoundary = canonicalDirectory(boundaryRoot);
		var stat = switch FileSync.lstat(path) {
			case Ok(value): value;
			case Error(_): fail(detail);
		};
		if (!LuvFile.testMode([IFREG], stat.mode))
			fail(detail);
		var canonical = switch FileSync.realPath(path) {
			case Ok(value): normalizedPath(value.toString());
			case Error(_): fail(detail);
		};
		if (!StringTools.startsWith(canonical, canonicalBoundary + "/"))
			fail(detail);
		var bytes = File.getBytes(canonical);
		if (bytes.length > maximum)
			fail(detail);
		if (Bytes.ofString(bytes.toString()).compare(bytes) != 0)
			fail(detail);
		return bytes;
	}

	static function canonicalDirectory(path:String):String {
		return switch FileSync.realPath(path) {
			case Ok(value):
				var canonical = normalizedPath(value.toString());
				if (!FileSystem.isDirectory(canonical))
					fail("The support dependency package directory is unavailable.");
				canonical;
			case Error(_): fail("The support dependency package directory is unavailable.");
		};
	}

	static function safeRelativePath(value:String):String {
		var normalized = normalizedPath(value);
		if (normalized.length == 0 || Path.isAbsolute(normalized) || normalized == ".."
			|| StringTools.startsWith(normalized, "../") || normalized.indexOf("/../") >= 0
			|| normalized.indexOf("//") >= 0 || value.indexOf("\\") >= 0 || value.indexOf(":") >= 0
			|| normalized != value)
			fail("A support dependency policy path is not canonical.");
		return normalized;
	}

	static function parseObject(encoded:String, label:String):DynamicAccess<Dynamic> {
		var raw:Dynamic;
		try {
			raw = Json.parse(encoded);
		} catch (_:Exception) {
			fail("The " + label + " is not valid JSON.");
		}
		return objectValue(raw, label);
	}

	static function objectValue(value:Dynamic, label:String):DynamicAccess<Dynamic> {
		if (value == null)
			fail("The " + label + " must be an object.");
		return switch Type.typeof(value) {
			case TObject: cast value;
			case _: fail("The " + label + " must be an object.");
		};
	}

	static function arrayValue(value:Dynamic, label:String):Array<Dynamic> {
		if (value == null || !Std.isOfType(value, Array))
			fail("The " + label + " must be an array.");
		return cast value;
	}

	static function stringArray(value:Dynamic, label:String):Array<String> {
		var output:Array<String> = [];
		for (entry in arrayValue(value, label))
			output.push(stringValue(entry, label + " entry"));
		return output;
	}

	static function stringValue(value:Dynamic, label:String):String {
		if (value == null || !Std.isOfType(value, String))
			fail("The " + label + " must be a string.");
		return cast value;
	}

	static function boolValue(value:Dynamic, label:String):Bool {
		return switch Type.typeof(value) {
			case TBool: cast value;
			case _: fail("The " + label + " must be a boolean.");
		};
	}

	static function integerValue(value:Dynamic, label:String):Int {
		return switch Type.typeof(value) {
			case TInt: cast value;
			case _: fail("The " + label + " must be an integer.");
		};
	}

	static function requireKeys(value:DynamicAccess<Dynamic>, expected:Array<String>, label:String):Void {
		var actual = [for (key in value.keys()) key];
		actual.sort(compareText);
		var wanted = expected.copy();
		wanted.sort(compareText);
		if (actual.length != wanted.length)
			fail("The " + label + " has unexpected fields.");
		for (index in 0...wanted.length)
			if (actual[index] != wanted[index])
				fail("The " + label + " has unexpected fields.");
	}

	static function normalizedPath(path:String):String {
		return Path.normalize(path).split("\\").join("/");
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : (left > right ? 1 : 0);
	}

	static function fail<T>(detail:String):T {
		throw new SupportCrateDependencyPlanningFailure(detail);
	}
}
#end
