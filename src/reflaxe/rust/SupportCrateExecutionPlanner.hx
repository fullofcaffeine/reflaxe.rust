package reflaxe.rust;

#if macro
import haxe.Exception;
import haxe.Json;
import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import eval.luv.File as LuvFile;
import eval.luv.File.FileAccessFlag;
import eval.luv.File.FileSync;
import eval.luv.Path as LuvPath;
import eval.luv.Result;
import reflaxe.rust.SupportCratePlan.SupportCratePlan;
import reflaxe.rust.SupportCrateDependencyPolicy.SupportCrateDependencyPlan;
import reflaxe.rust.SupportCrateProcessRunner.SupportCrateProcessResult;
import reflaxe.rust.emit.SupportCrateProjectEmitter.SupportCratePublication;
import reflaxe.rust.emit.SupportCrateProjectEmitter.SupportCratePublishedFile;

/** Stable failure from the private Cargo execution plan. */
final class SupportCrateExecutionFailure extends Exception {}

private typedef SupportCrateMetadataPackage = {
	var name:String;
	var version:String;
	var manifestPath:String;
}

private typedef SupportCrateInputFact = {
	var path:String;
	var size:Int;
	var sha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
}

private typedef SupportCrateToolFacts = {
	var cargo:String;
	var rustc:String;
	var cargoVersion:String;
	var rustcVersion:String;
	var hostTarget:String;
	var cargoSha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
	var rustcSha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
}

/**
	Validates admitted support source through one private Cargo and rustc execution plan.

	Why
	- File admission proves which bytes entered the compiler, but Rust can name more source through
	  `#[path]`, `include!`, and macro-generated include paths.
	- Publishing before rustc reports its real inputs would let Cargo compile bytes that the immutable
	  source plan never owned.

	What
	- Materializes only the candidate support publication and package-governed dependency bytes into
	  a private directory.
	- Runs one exact Cargo/rustc pair with an empty Cargo home, offline mode, a closed environment,
	  warnings denied, an explicit selected target, and a generated locked support-only workspace.
	- Accepts only library packages and rustc dep-info inputs below that private directory.

	How
	- The shared bounded process runner drains both output pipes and owns the deadline.
	- Cargo metadata is decoded immediately at its unavoidable JSON boundary into typed local facts.
	- The returned publication adds only path-free lock and execution records. The private directory
	  is removed before success becomes authoritative.
**/
final class SupportCrateExecutionPlanner {
	static inline final PROCESS_MILLISECONDS = 60 * 1000;
	static inline final MAX_STDOUT_BYTES = 8 * 1024 * 1024;
	static inline final MAX_STDERR_BYTES = 512 * 1024;

	public static function validate(plan:SupportCratePlan, publication:SupportCratePublication,
		dependencyPlan:SupportCrateDependencyPlan, cargoCommand:Null<String>, target:Null<String>):SupportCratePublication {
		if (plan == null || plan.isEmpty())
			return publication;

		var tools = resolveToolchain(cargoCommand);
		var executionTarget = target == null || target.length == 0 ? tools.hostTarget : target;
		var tempRoot = switch LuvPath.tmpdir() {
			case Ok(value): value.toString();
			case Error(_): fail("The private execution directory is unavailable.");
		};
		var privateRoot = switch FileSync.mkdtemp(tempRoot + "/hxrs-support-execution-XXXXXX") {
			case Ok(value): value.toString();
			case Error(_): fail("The private execution directory could not be created.");
		};
		privateRoot = canonicalExistingPath(privateRoot,
			"The private execution directory could not be resolved.");
		var completed:Null<SupportCratePublication> = null;
		var pendingError:Null<Exception> = null;
		try {
			materializePublication(privateRoot, publication);
			var memberValues = publication.workspaceMembers();
			var rootManifest = renderWorkspaceManifest(memberValues);
			File.saveContent(privateRoot + "/Cargo.toml", rootManifest);
			createDirectory(privateRoot + "/cargo-home");
			createDirectory(privateRoot + "/target");
			createDirectory(privateRoot + "/home");
			createDirectory(privateRoot + "/tmp");
			var environment = closedEnvironment(privateRoot, tools.cargo, tools.rustc);
			var manifestPath = privateRoot + "/Cargo.toml";

			runCargo(tools.cargo, ["generate-lockfile", "--manifest-path", manifestPath, "--offline", "--quiet"],
				privateRoot, environment, false);
			var metadata = runCargo(tools.cargo,
				["metadata", "--manifest-path", manifestPath, "--format-version", "1", "--locked", "--offline", "--quiet"],
				privateRoot, environment, true);
			var packages = validateMetadata(metadata.toString(), privateRoot, plan, dependencyPlan);
			var checkArguments = ["check", "--workspace", "--all-targets", "--manifest-path", manifestPath, "--locked", "--offline", "--quiet"];
			checkArguments.push("--target");
			checkArguments.push(executionTarget);
			runCargo(tools.cargo, checkArguments, privateRoot, environment, false);
			var inputs = validateDepInfo(privateRoot, plan, dependencyPlan);
			var finalToolFacts = inspectToolchain(tools.cargo, tools.rustc);
			if (tools.cargoVersion != finalToolFacts.cargoVersion || tools.rustcVersion != finalToolFacts.rustcVersion
				|| tools.hostTarget != finalToolFacts.hostTarget
				|| tools.cargoSha256 != finalToolFacts.cargoSha256 || tools.rustcSha256 != finalToolFacts.rustcSha256)
				fail("The selected Cargo/rustc pair changed during private validation.");

			var lockBytes = File.getBytes(privateRoot + "/Cargo.lock");
			var extraFiles = publication.files();
			extraFiles.push(new SupportCratePublishedFile("support-crates/execution.Cargo.lock", lockBytes.toString()));
			extraFiles.push(new SupportCratePublishedFile("support-crates/execution-plan.json",
				renderExecutionPlan(tools, executionTarget, rootManifest, lockBytes, packages, inputs)));
			extraFiles.sort((left, right) -> compareText(left.relativePath, right.relativePath));
			completed = new SupportCratePublication(extraFiles, publication.dependencyLines(), publication.workspaceMembers());
		} catch (error:Exception) {
			pendingError = error;
		}
		if (!removeTree(privateRoot))
			fail("The private execution directory could not be removed completely.");
		if (pendingError != null)
			throw pendingError;
		if (completed == null)
			fail("The private execution plan produced no result.");
		return completed;
	}

	static function resolveToolchain(cargoCommand:Null<String>):SupportCrateToolFacts {
		var cargo = resolveExecutable(cargoCommand == null || cargoCommand.length == 0 ? "cargo" : cargoCommand);
		if (cargo == null)
			fail("The selected Cargo executable is unavailable.");
		var rustcCandidate = Path.join([Path.directory(cargo), Sys.systemName() == "Windows" ? "rustc.exe" : "rustc"]);
		var rustc = executableFile(rustcCandidate) ? canonicalExistingPath(rustcCandidate,
			"The selected rustc executable could not be resolved.") : null;
		if (rustc == null)
			fail("Cargo has no executable rustc sibling.");
		return inspectToolchain(cargo, rustc);
	}

	static function inspectToolchain(cargo:String, rustc:String):SupportCrateToolFacts {
		var cargoVersion = toolVersion(cargo, "cargo");
		var rustcVersion = toolVersion(rustc, "rustc");
		if (cargoVersion != rustcVersion)
			fail("Cargo and rustc must have the same release version.");
		if (compareVersions(rustcVersion, RustToolchainPolicy.MINIMUM_SUPPORTED_RUST) < 0)
			fail("The selected Rust toolchain is older than the supported minimum.");
		return {
			cargo: cargo,
			rustc: rustc,
			cargoVersion: cargoVersion,
			rustcVersion: rustcVersion,
			hostTarget: rustcHostTarget(rustc),
			cargoSha256: toolDigest(cargo),
			rustcSha256: toolDigest(rustc)
		};
	}

	static function rustcHostTarget(rustc:String):String {
		return switch SupportCrateProcessRunner.run(rustc, ["-vV"], Bytes.alloc(0), null, null,
			15 * 1000, 32 * 1024, 16 * 1024) {
			case Failed(_): fail("The selected rustc executable did not report its host target.");
			case Completed(output):
				if (output.stderr.length != 0)
					fail("The selected rustc executable wrote unexpected stderr.");
				var host:Null<String> = null;
				for (line in output.stdout.toString().split("\n")) {
					if (StringTools.startsWith(line, "host: ")) {
						if (host != null)
							fail("The selected rustc host target was not canonical.");
						host = line.substr(6);
					}
				}
				if (host == null || host.length == 0 || host.length > 128 || ~/[^A-Za-z0-9_.-]/.match(host))
					fail("The selected rustc host target was not canonical.");
				host;
		};
	}

	/**
		Computes one exact executable digest without making large compiler binaries a slow macro input.

		Why
		- The execution record needs the exact Cargo and rustc bytes, not only their version strings.
		- Haxe's pure evaluator SHA-256 implementation takes several seconds for each tool binary.

		What
		- Uses the fixed macOS system `shasum` utility on the only host currently admitted by the
		  packaged support-source helper.
		- Falls back to Haxe SHA-256 on future hosts, so the security check remains closed.

		How
		- The bounded process runner invokes an absolute executable and accepts only one lowercase
		  64-digit digest followed by the exact canonical input path.
		- The digest text is retained, but the machine-local path is never published.
	**/
	static function toolDigest(path:String):String {
		if (Sys.systemName() != "Mac" || !executableFile("/usr/bin/shasum"))
			return RustContentDigest.sha256Hex(File.getBytes(path));
		var environment:Map<String, String> = [];
		environment.set("LANG", "C");
		environment.set("LC_ALL", "C");
		environment.set("PATH", "/usr/bin:/bin");
		environment.set("PERL5LIB", "");
		environment.set("PERL5OPT", "");
		return switch SupportCrateProcessRunner.run("/usr/bin/shasum", ["-a", "256", path], Bytes.alloc(0),
			null, environment, 30 * 1000, 4 * 1024, 4 * 1024) {
			case Failed(_): fail("The selected toolchain executable could not be hashed.");
			case Completed(output):
				if (output.stderr.length != 0)
					fail("The selected toolchain executable could not be hashed.");
				var line = StringTools.trim(output.stdout.toString());
				var separator = line.indexOf("  ");
				if (separator != 64 || line.substr(separator + 2) != path)
					fail("The selected toolchain digest output was not canonical.");
				var digest = line.substr(0, 64);
				if (~/[^0-9a-f]/.match(digest))
					fail("The selected toolchain digest output was not canonical.");
				digest;
		};
	}

	static function toolVersion(executable:String, toolName:String):String {
		return switch SupportCrateProcessRunner.run(executable, ["--version"], Bytes.alloc(0), null, null,
			15 * 1000, 16 * 1024, 16 * 1024) {
			case Failed(_): fail("The selected " + toolName + " executable did not report its version.");
			case Completed(output):
				if (output.stderr.length != 0)
					fail("The selected " + toolName + " executable wrote unexpected stderr.");
				var line = StringTools.trim(output.stdout.toString());
				var prefix = toolName + " ";
				if (!StringTools.startsWith(line, prefix))
					fail("The selected " + toolName + " version is not canonical: " + line);
				var version = line.substr(prefix.length).split(" ")[0];
				if (parseVersion(version) == null)
					fail("The selected " + toolName + " version is not canonical: " + line);
				version;
		};
	}

	static function resolveExecutable(command:String):Null<String> {
		if (Path.isAbsolute(command) || command.indexOf("/") >= 0 || command.indexOf("\\") >= 0) {
			var candidate = normalizedPath(FileSystem.fullPath(command));
			return executableFile(candidate) ? canonicalExistingPath(candidate,
				"The selected Cargo executable could not be resolved.") : null;
		}
		var pathValue = Sys.getEnv("PATH");
		if (pathValue == null)
			return null;
		var separator = Sys.systemName() == "Windows" ? ";" : ":";
		var suffixes = Sys.systemName() == "Windows" ? [".exe", ".cmd", ".bat", ""] : [""];
		for (directory in pathValue.split(separator)) {
			if (directory.length == 0)
				continue;
			for (suffix in suffixes) {
				var candidate = Path.normalize(Path.join([directory, command + suffix]));
				if (executableFile(candidate))
					return canonicalExistingPath(candidate,
						"The selected Cargo executable could not be resolved.");
			}
		}
		return null;
	}

	static function executableFile(path:String):Bool {
		try {
			if (!FileSystem.exists(path) || FileSystem.isDirectory(path))
				return false;
			return switch FileSync.access(path, [X_OK]) {
				case Ok(_): true;
				case Error(_): false;
			};
		} catch (_:Exception) {
			return false;
		}
	}

	static function closedEnvironment(root:String, cargo:String, rustc:String):Map<String, String> {
		var environment:Map<String, String> = [];
		environment.set("HOME", root + "/home");
		environment.set("USERPROFILE", root + "/home");
		environment.set("CARGO_HOME", root + "/cargo-home");
		environment.set("CARGO_TARGET_DIR", root + "/target");
		environment.set("CARGO_NET_OFFLINE", "true");
		environment.set("CARGO_TERM_COLOR", "never");
		environment.set("CARGO_INCREMENTAL", "0");
		environment.set("RUSTC", rustc);
		environment.set("RUSTFLAGS", "-Dwarnings");
		environment.set("TMPDIR", root + "/tmp");
		environment.set("TMP", root + "/tmp");
		environment.set("TEMP", root + "/tmp");
		environment.set("LC_ALL", "C");
		environment.set("LANG", "C");
		environment.set("PATH", Path.directory(cargo) + ":/usr/bin:/bin");
		return environment;
	}

	static function runCargo(cargo:String, arguments:Array<String>, root:String, environment:Map<String, String>, capture:Bool):Bytes {
		return switch SupportCrateProcessRunner.run(cargo, arguments, Bytes.alloc(0), root, environment,
			PROCESS_MILLISECONDS, MAX_STDOUT_BYTES, MAX_STDERR_BYTES) {
			case Failed(_): fail("Cargo rejected the private support workspace.");
			case Completed(output):
				if (output.stderr.length != 0)
					fail("Cargo wrote unexpected diagnostics for the private support workspace.");
				if (!capture && output.stdout.length != 0)
					fail("Cargo wrote unexpected output for the private support workspace.");
				output.stdout;
		};
	}

	static function materializePublication(root:String, publication:SupportCratePublication):Void {
		for (file in publication.files()) {
			var path = Path.normalize(file.relativePath);
			if (Path.isAbsolute(path) || path == ".." || StringTools.startsWith(path, "../") || path.indexOf("/../") >= 0)
				fail("A candidate publication path escaped the private workspace.");
			var full = root + "/" + path;
			createDirectory(Path.directory(full));
			File.saveContent(full, file.content);
		}
	}

	static function createDirectory(path:String):Void {
		if (path == null || path.length == 0 || FileSystem.exists(path))
			return;
		createDirectory(Path.directory(path));
		FileSystem.createDirectory(path);
	}

	static function renderWorkspaceManifest(members:Array<String>):String {
		var values = members.copy();
		values.sort(compareText);
		return "[workspace]\nresolver = \"" + RustToolchainPolicy.GENERATED_CARGO_RESOLVER_VERSION + "\"\nmembers = ["
			+ [for (member in values) jsonString(member)].join(", ") + "]\n";
	}

	static function validateMetadata(encoded:String, root:String, plan:SupportCratePlan,
		dependencyPlan:SupportCrateDependencyPlan):Array<SupportCrateMetadataPackage> {
		var raw:Dynamic;
		try {
			raw = Json.parse(encoded);
		} catch (_:Exception) {
			fail("Cargo metadata was not valid JSON.");
		}
		var object:haxe.DynamicAccess<Dynamic> = objectValue(raw, "Cargo metadata");
		var rawPackages = arrayValue(object.get("packages"), "Cargo metadata packages");
		var expectedVersions:Map<String, String> = [];
		var expectedManifests:Map<String, String> = [];
		for (entry in plan.entries())
		{
			expectedVersions.set(entry.request.name, "0.0.0");
			expectedManifests.set(entry.request.name, "support-crates/" + entry.request.name + "/Cargo.toml");
		}
		for (dependency in dependencyPlan.packages()) {
			expectedVersions.set(dependency.name, dependency.version);
			expectedManifests.set(dependency.name, dependency.outputRoot() + "/Cargo.toml");
		}
		var packages:Array<SupportCrateMetadataPackage> = [];
		for (rawPackage in rawPackages) {
			var packageObject = objectValue(rawPackage, "Cargo metadata package");
			var name = stringValue(packageObject.get("name"), "Cargo package name");
			var version = stringValue(packageObject.get("version"), "Cargo package version");
			var manifestPath = stringValue(packageObject.get("manifest_path"), "Cargo manifest path");
			if (!expectedVersions.exists(name) || expectedVersions.get(name) != version)
				fail("Cargo metadata contained an undeclared package.");
			if (packageObject.get("source") != null || packageObject.get("links") != null)
				fail("Cargo metadata contained external source or native-link authority.");
			var targets = arrayValue(packageObject.get("targets"), "Cargo targets");
			if (targets.length != 1)
				fail("A support package exposed more than one Cargo target.");
			var target = objectValue(targets[0], "Cargo target");
			var kinds = stringArray(target.get("kind"), "Cargo target kind");
			var crateTypes = stringArray(target.get("crate_types"), "Cargo crate types");
			if (kinds.length != 1 || kinds[0] != "lib" || crateTypes.length != 1 || crateTypes[0] != "lib")
				fail("A support package exposed a non-library Cargo target.");
			var canonicalManifest = canonicalExistingPath(manifestPath,
				"Cargo selected a manifest that could not be resolved.");
			var relativeManifest = expectedManifests.get(name);
			if (relativeManifest == null)
				fail("Cargo metadata contained an undeclared package.");
			var expectedManifest = canonicalExistingPath(root + "/" + relativeManifest,
				"A declared package manifest could not be resolved.");
			if (canonicalManifest != expectedManifest)
				fail("Cargo metadata selected a manifest outside the declared support package.");
			if (packages.filter(value -> value.name == name).length > 0)
				fail("Cargo metadata duplicated a support package.");
			packages.push({name: name, version: version, manifestPath: relativeManifest});
		}
		var expectedCount = 0;
		for (_ in expectedVersions.keys())
			expectedCount++;
		if (packages.length != expectedCount)
			fail("Cargo metadata omitted a declared support package.");
		packages.sort((left, right) -> compareText(left.name, right.name));
		return packages;
	}

	static function validateDepInfo(root:String, plan:SupportCratePlan,
		dependencyPlan:SupportCrateDependencyPlan):Array<SupportCrateInputFact> {
		var depInfoFiles:Array<String> = [];
		collectFiles(root + "/target", path -> StringTools.endsWith(path, ".d"), depInfoFiles);
		if (depInfoFiles.length == 0)
			fail("rustc produced no dependency information.");
		var inputs:Map<String, SupportCrateInputFact> = [];
		var canonicalRoot = canonicalExistingPath(root,
			"The private execution directory could not be resolved.");
		for (depInfoPath in depInfoFiles) {
			for (input in makefileInputs(File.getContent(depInfoPath))) {
				var candidate = Path.isAbsolute(input) ? input : Path.join([root, input]);
				if (!FileSystem.exists(candidate) || FileSystem.isDirectory(candidate))
					fail("rustc dependency information named an unavailable source input.");
				var canonical = canonicalExistingPath(candidate,
					"rustc dependency information named an unresolved source input.");
				if (canonical != canonicalRoot && !StringTools.startsWith(canonical, canonicalRoot + "/"))
					fail("rustc consumed a source input outside the private support workspace.");
				var relative = canonical.substr(canonicalRoot.length + 1);
				if (!inputs.exists(relative)) {
					var bytes = File.getBytes(canonical);
					inputs.set(relative, {path: relative, size: bytes.length, sha256: RustContentDigest.sha256Hex(bytes)});
				}
			}
		}
		for (entry in plan.entries()) {
			var required = "support-crates/" + entry.request.name + "/src/lib.rs";
			if (!inputs.exists(required))
				fail("rustc dependency information omitted a support library root.");
		}
		for (dependency in dependencyPlan.packages()) {
			var required = dependency.outputRoot() + "/src/lib.rs";
			if (!inputs.exists(required))
				fail("rustc dependency information omitted a governed dependency library root.");
		}
		var result = [for (input in inputs) input];
		result.sort((left, right) -> compareText(left.path, right.path));
		return result;
	}

	static function collectFiles(root:String, accept:String->Bool, output:Array<String>):Void {
		if (!FileSystem.exists(root) || !FileSystem.isDirectory(root))
			return;
		var names = FileSystem.readDirectory(root);
		names.sort(compareText);
		for (name in names) {
			var path = Path.join([root, name]);
			if (FileSystem.isDirectory(path))
				collectFiles(path, accept, output);
			else if (accept(path))
				output.push(path);
		}
	}

	static function makefileInputs(content:String):Array<String> {
		var result:Array<String> = [];
		for (line in content.split("\n")) {
			var colon = line.indexOf(":");
			if (colon < 0)
				continue;
			for (token in escapedWords(line.substr(colon + 1)))
				if (result.indexOf(token) < 0)
					result.push(token);
		}
		return result;
	}

	static function escapedWords(value:String):Array<String> {
		var result:Array<String> = [];
		var current = new StringBuf();
		var hasValue = false;
		var escaped = false;
		for (index in 0...value.length) {
			var code = value.charCodeAt(index);
			if (escaped) {
				current.addChar(code);
				hasValue = true;
				escaped = false;
			} else if (code == 92) {
				escaped = true;
			} else if (code == 32 || code == 9 || code == 13) {
				if (hasValue) {
					result.push(current.toString());
					current = new StringBuf();
					hasValue = false;
				}
			} else {
				current.addChar(code);
				hasValue = true;
			}
		}
		if (escaped)
			current.add("\\");
		if (hasValue || escaped)
			result.push(current.toString());
		return result;
	}

	static function renderExecutionPlan(tools:SupportCrateToolFacts, target:String, rootManifest:String,
		lockBytes:Bytes, packages:Array<SupportCrateMetadataPackage>,
		inputs:Array<SupportCrateInputFact>):String {
		var output = new StringBuf();
		output.add("{\n  \"schemaVersion\": 1,\n");
		output.add("  \"cargoVersion\": " + jsonString(tools.cargoVersion) + ",\n");
		output.add("  \"cargoSha256\": " + jsonString(tools.cargoSha256) + ",\n");
		output.add("  \"rustcVersion\": " + jsonString(tools.rustcVersion) + ",\n");
		output.add("  \"rustcSha256\": " + jsonString(tools.rustcSha256) + ",\n");
		output.add("  \"target\": " + jsonString(target) + ",\n");
		output.add("  \"offline\": true,\n  \"locked\": true,\n");
		output.add("  \"workspaceManifestSha256\": " + jsonString(RustContentDigest.sha256Hex(Bytes.ofString(rootManifest))) + ",\n");
		output.add("  \"lockSha256\": " + jsonString(RustContentDigest.sha256Hex(lockBytes)) + ",\n");
		output.add("  \"packages\": [");
		for (index in 0...packages.length) {
			var value = packages[index];
			output.add(index == 0 ? "\n" : ",\n");
			output.add("    {\"name\": " + jsonString(value.name) + ", \"version\": " + jsonString(value.version)
				+ ", \"manifestPath\": " + jsonString(value.manifestPath) + "}");
		}
		output.add(packages.length == 0 ? "],\n" : "\n  ],\n");
		output.add("  \"rustcInputs\": [");
		for (index in 0...inputs.length) {
			var value = inputs[index];
			output.add(index == 0 ? "\n" : ",\n");
			output.add("    {\"path\": " + jsonString(value.path) + ", \"size\": " + value.size
				+ ", \"sha256\": " + jsonString(value.sha256) + "}");
		}
		output.add(inputs.length == 0 ? "]\n" : "\n  ]\n");
		output.add("}\n");
		return output.toString();
	}

	static function objectValue(value:Dynamic, label:String):haxe.DynamicAccess<Dynamic> {
		if (value == null)
			fail(label + " must be an object.");
		return switch Type.typeof(value) {
			case TObject: cast value;
			case _: fail(label + " must be an object.");
		};
	}

	static function arrayValue(value:Dynamic, label:String):Array<Dynamic> {
		if (value == null || !Std.isOfType(value, Array))
			fail(label + " must be an array.");
		return cast value;
	}

	static function stringValue(value:Dynamic, label:String):String {
		if (value == null || !Std.isOfType(value, String))
			fail(label + " must be a string.");
		return cast value;
	}

	static function stringArray(value:Dynamic, label:String):Array<String> {
		var raw = arrayValue(value, label);
		var result:Array<String> = [];
		for (entry in raw)
			result.push(stringValue(entry, label + " entry"));
		return result;
	}

	static function parseVersion(value:String):Null<Array<Int>> {
		var parts = value.split(".");
		if (parts.length != 3)
			return null;
		var result:Array<Int> = [];
		for (part in parts) {
			if (part.length == 0 || ~/[^0-9]/.match(part))
				return null;
			var parsed = Std.parseInt(part);
			if (parsed == null)
				return null;
			result.push(parsed);
		}
		return result;
	}

	static function compareVersions(left:String, right:String):Int {
		var leftParts = parseVersion(left);
		var rightParts = parseVersion(right);
		if (leftParts == null || rightParts == null)
			return -1;
		for (index in 0...leftParts.length) {
			if (leftParts[index] < rightParts[index])
				return -1;
			if (leftParts[index] > rightParts[index])
				return 1;
		}
		return 0;
	}

	static function jsonString(value:String):String {
		return Json.stringify(value);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : (left > right ? 1 : 0);
	}

	static function normalizedPath(path:String):String {
		return Path.normalize(path).split("\\").join("/");
	}

	/** Resolves one existing input to the filesystem's physical spelling before boundary checks. */
	static function canonicalExistingPath(path:String, detail:String):String {
		return switch FileSync.realPath(path) {
			case Ok(value): normalizedPath(value.toString());
			case Error(_): fail(detail);
		};
	}

	static function removeTree(root:String):Bool {
		try {
			if (!FileSystem.exists(root))
				return true;
			var names = FileSystem.readDirectory(root);
			for (name in names) {
				var path = Path.join([root, name]);
				var stat = switch FileSync.lstat(path) {
					case Ok(value): value;
					case Error(_): return false;
				};
				if (LuvFile.testMode([IFDIR], stat.mode)) {
					if (!removeTree(path))
						return false;
				} else {
					FileSystem.deleteFile(path);
				}
			}
			FileSystem.deleteDirectory(root);
			return !FileSystem.exists(root);
		} catch (_:Exception) {
			return false;
		}
	}

	static function fail<T>(detail:String):T {
		throw new SupportCrateExecutionFailure(detail);
	}
}
#end
