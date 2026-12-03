package reflaxe.rust.emit;

#if macro
import haxe.Exception;
import reflaxe.rust.RustContentDigest;
import haxe.io.Bytes;
import reflaxe.rust.SupportCrateDependencyPolicy.SupportCrateDependencyPlan;
import reflaxe.rust.SupportCrateManifestRenderer;
import reflaxe.rust.SupportCratePlan.SupportCratePlan;
import reflaxe.rust.SupportCratePlan.SupportCratePlanEntry;
import reflaxe.rust.SupportCrateRequestPlan.SupportCrateRequest;
import reflaxe.rust.SupportCrateRequestPlan.SupportCrateUnsafePolicy;

/**
	One prevalidated compiler-owned project file.

	Why / What / How
	- Reflaxe needs a relative path and final text for each generated file.
	- This value carries only output facts that the publication planner already accepted.
	- It has no source path or filesystem operation.
**/
final class SupportCratePublishedFile {
	public final relativePath:String;
	public final content:String;

	public function new(relativePath:String, content:String) {
		this.relativePath = relativePath;
		this.content = content;
	}
}

/**
	Immutable Stage 3 output registered with Reflaxe's existing project writer.

	Why / What / How
	- Cargo files, dependency lines, and workspace members must come from one collision-checked plan.
	- This value groups those three outputs after all semantic checks succeed.
	- The constructor and accessors copy arrays so a later compiler phase cannot change the decision.
**/
final class SupportCratePublication {
	final fileValues:Array<SupportCratePublishedFile>;
	final dependencyLineValues:Array<String>;
	final workspaceMemberValues:Array<String>;

	public function new(files:Array<SupportCratePublishedFile>, dependencyLines:Array<String>, workspaceMembers:Array<String>) {
		this.fileValues = files.copy();
		this.dependencyLineValues = dependencyLines.copy();
		this.workspaceMemberValues = workspaceMembers.copy();
	}

	public static function empty():SupportCratePublication {
		return new SupportCratePublication([], [], []);
	}

	public function isEmpty():Bool {
		return fileValues.length == 0;
	}

	public function files():Array<SupportCratePublishedFile> {
		return fileValues.copy();
	}

	public function dependencyLines():Array<String> {
		return dependencyLineValues.copy();
	}

	public function workspaceMembers():Array<String> {
		return workspaceMemberValues.copy();
	}
}

/**
	Stable project-planning failure reported at the owning Haxe declaration.

	Why / What / How
	- A name or output collision must stop before the generated-file writer changes public output.
	- The emitter throws this closed type for a rejected publication decision.
	- `RustCompiler` converts it to the stable Cargo conflict diagnostic at the first metadata owner.
**/
final class SupportCratePublicationFailure extends Exception {}

private typedef PublishedSourceFact = {
	var path:String;
	var sourceSize:Int;
	var sourceSha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
	var emittedSize:Int;
	var emittedSha256:String; // numeric-suffix-guard: allow-standard-encoding (SHA-256)
	var content:String;
}

private typedef PublishedCrateFact = {
	var request:SupportCrateRequest;
	var owners:Array<String>;
	var contentIdentity:String;
	var files:Array<PublishedSourceFact>;
}

/**
	Builds the complete support-crate portion of one generated Cargo project.

	Why / What / How
	- Source admission already owns exact validated bytes. Reopening the authored path during output
	  would discard that security decision and reintroduce a pathname replacement race.
	- This emitter derives every relative file, Cargo dependency, lint prefix, digest, and plan record
	  from the immutable `SupportCratePlan`. Cargo namespace checks finish before source admission.
	- The returned files enter Reflaxe's normal generated-file set. A rejected plan therefore fails
	  before the project writer changes public output, while a later safe compile removes stale tracked
	  support files through the same owner as ordinary generated Rust.
**/
final class SupportCrateProjectEmitter {
	public static function build(plan:SupportCratePlan, dependencyPlan:SupportCrateDependencyPlan):SupportCratePublication {
		if (plan == null || plan.isEmpty())
			return SupportCratePublication.empty();

		var outputFiles:Array<SupportCratePublishedFile> = [];
		var outputPaths:Map<String, Bool> = [];
		var dependencyLines:Array<String> = [];
		var workspaceMembers:Array<String> = [];
		var crateFacts:Array<PublishedCrateFact> = [];
		for (entry in plan.entries()) {
			var facts = publishedFacts(entry, dependencyPlan);
			crateFacts.push(facts);
			dependencyLines.push(entry.request.name + ' = { path = "support-crates/' + entry.request.name + '" }');
			workspaceMembers.push('support-crates/' + entry.request.name);
			for (file in facts.files)
				addOutputFile(outputFiles, outputPaths, 'support-crates/' + entry.request.name + '/' + file.path, file.content);
		}
		for (dependency in dependencyPlan.packages()) {
			var outputRoot = dependency.outputRoot();
			workspaceMembers.push(outputRoot);
			addOutputFile(outputFiles, outputPaths, outputRoot + "/Cargo.toml",
				SupportCrateManifestRenderer.renderGovernedPackage(dependency).toString());
			for (file in dependency.files())
				addOutputFile(outputFiles, outputPaths, outputRoot + "/" + file.relativePath, file.bytes().toString());
		}
		addOutputFile(outputFiles, outputPaths, "support-crates/plan.json", renderPlan(crateFacts, dependencyPlan));
		outputFiles.sort((a, b) -> compareText(a.relativePath, b.relativePath));
		dependencyLines.sort(compareText);
		workspaceMembers.sort(compareText);
		return new SupportCratePublication(outputFiles, dependencyLines, workspaceMembers);
	}

	static function publishedFacts(entry:SupportCratePlanEntry, dependencyPlan:SupportCrateDependencyPlan):PublishedCrateFact {
		var request = entry.request;
		var files:Array<PublishedSourceFact> = [];
		for (source in entry.sourceFiles()) {
			var sourceBytes = source.bytes();
			var content = source.relativePath == "Cargo.toml"
				? SupportCrateManifestRenderer.renderPublished(request, dependencyPlan).toString()
				: sourceBytes.toString();
			if (source.relativePath == "src/lib.rs")
				content = lintPrefix(request.unsafePolicy) + content;
			var emittedBytes = Bytes.ofString(content);
			files.push({
				path: source.relativePath,
				sourceSize: sourceBytes.length,
				sourceSha256: source.sha256,
				emittedSize: emittedBytes.length,
				emittedSha256: RustContentDigest.sha256Hex(emittedBytes),
				content: content
			});
		}
		files.sort((a, b) -> compareText(a.path, b.path));

		var owners:Array<String> = [];
		for (owner in request.owners())
			if (owners.indexOf(owner.declaration) < 0)
				owners.push(owner.declaration);
		owners.sort(compareText);
		return {
			request: request,
			owners: owners,
			contentIdentity: "sha256:" + publicationDigest(request, files),
			files: files
		};
	}

	static function publicationDigest(request:SupportCrateRequest, files:Array<PublishedSourceFact>):String {
		var framed = new StringBuf();
		addDigestField(framed, request.name);
		addDigestField(framed, request.sourceRoot);
		addDigestField(framed, Std.string(request.unsafePolicy));
		for (target in request.targets())
			addDigestField(framed, target);
		for (dependency in request.dependencies()) {
			addDigestField(framed, dependency.name);
			addDigestField(framed, dependency.version);
			addDigestField(framed, dependency.defaultFeatures ? "true" : "false");
			for (feature in dependency.features())
				addDigestField(framed, feature);
		}
		for (file in files) {
			addDigestField(framed, file.path);
			addDigestField(framed, Std.string(file.emittedSize));
			addDigestField(framed, file.emittedSha256);
		}
		return RustContentDigest.sha256Hex(Bytes.ofString(framed.toString()));
	}

	static function addDigestField(output:StringBuf, value:String):Void {
		var bytes = Bytes.ofString(value);
		output.add(bytes.length);
		output.add(":");
		output.add(value);
		output.add("\n");
	}

	static function lintPrefix(policy:SupportCrateUnsafePolicy):String {
		return policy == SupportCrateUnsafePolicy.Forbid ? "#![forbid(unsafe_code)]\n" : "#![allow(unsafe_code)]\n";
	}

	static function renderPlan(crates:Array<PublishedCrateFact>, dependencyPlan:SupportCrateDependencyPlan):String {
		var output = new StringBuf();
		output.add("{\n  \"schemaVersion\": 2,\n  \"crates\": [");
		for (crateIndex in 0...crates.length) {
			var crate = crates[crateIndex];
			var request = crate.request;
			output.add(crateIndex == 0 ? "\n" : ",\n");
			output.add("    {\n");
			output.add('      "name": ' + jsonString(request.name) + ',\n');
			output.add('      "sourceRoot": ' + jsonString(request.sourceRoot) + ',\n');
			output.add('      "unsafePolicy": ' + jsonString(Std.string(request.unsafePolicy)) + ',\n');
			output.add('      "targets": ' + jsonStringArray(request.targets()) + ',\n');
			output.add('      "owners": ' + jsonStringArray(crate.owners) + ',\n');
			output.add('      "contentIdentity": ' + jsonString(crate.contentIdentity) + ',\n');
			output.add("      \"files\": [");
			for (fileIndex in 0...crate.files.length) {
				var file = crate.files[fileIndex];
				output.add(fileIndex == 0 ? "\n" : ",\n");
				output.add("        {\n");
				output.add('          "path": ' + jsonString(file.path) + ',\n');
				output.add('          "sourceSize": ' + file.sourceSize + ',\n');
				output.add('          "sourceSha256": ' + jsonString(file.sourceSha256) + ',\n');
				output.add('          "emittedSize": ' + file.emittedSize + ',\n');
				output.add('          "emittedSha256": ' + jsonString(file.emittedSha256) + '\n');
				output.add("        }");
			}
			output.add(crate.files.length == 0 ? "]\n" : "\n      ]\n");
			output.add("    }");
		}
		output.add(crates.length == 0 ? "],\n" : "\n  ],\n");
		output.add("  \"governedDependencies\": [");
		var dependencies = dependencyPlan.packages();
		for (dependencyIndex in 0...dependencies.length) {
			var dependency = dependencies[dependencyIndex];
			var manifest = SupportCrateManifestRenderer.renderGovernedPackage(dependency);
			output.add(dependencyIndex == 0 ? "\n" : ",\n");
			output.add("    {\n");
			output.add('      "name": ' + jsonString(dependency.name) + ',\n');
			output.add('      "version": ' + jsonString(dependency.version) + ',\n');
			output.add('      "license": ' + jsonString(dependency.license) + ',\n');
			output.add('      "outputRoot": ' + jsonString(dependency.outputRoot()) + ',\n');
			output.add('      "manifestSha256": ' + jsonString(RustContentDigest.sha256Hex(manifest)) + ',\n');
			output.add("      \"files\": [");
			var files = dependency.files();
			for (fileIndex in 0...files.length) {
				var file = files[fileIndex];
				output.add(fileIndex == 0 ? "\n" : ",\n");
				output.add('        {"path": ' + jsonString(file.relativePath) + ', "size": ' + file.bytes().length
					+ ', "sha256": ' + jsonString(file.sha256) + '}');
			}
			output.add(files.length == 0 ? "]\n" : "\n      ]\n");
			output.add("    }");
		}
		output.add(dependencies.length == 0 ? "]\n" : "\n  ]\n");
		output.add("}\n");
		return output.toString();
	}

	static function jsonStringArray(values:Array<String>):String {
		return "[" + [for (value in values) jsonString(value)].join(", ") + "]";
	}

	static function jsonString(value:String):String {
		var output = new StringBuf();
		output.add('"');
		for (index in 0...value.length) {
			var code = value.charCodeAt(index);
			switch (code) {
				case 8: output.add("\\b");
				case 9: output.add("\\t");
				case 10: output.add("\\n");
				case 12: output.add("\\f");
				case 13: output.add("\\r");
				case 34: output.add('\\"');
				case 92: output.add("\\\\");
				case value if (value < 32):
					var hex = StringTools.hex(value, 4).toLowerCase();
					output.add("\\u" + hex);
				case _: output.addChar(code);
			}
		}
		output.add('"');
		return output.toString();
	}

	static function addOutputFile(files:Array<SupportCratePublishedFile>, paths:Map<String, Bool>, path:String, content:String):Void {
		if (paths.exists(path))
			fail('Support-crate generated output collision at `' + path + '`.');
		paths.set(path, true);
		files.push(new SupportCratePublishedFile(path, content));
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : (left > right ? 1 : 0);
	}

	static function fail<T>(detail:String):T {
		throw new SupportCratePublicationFailure(detail);
	}
}
#end
