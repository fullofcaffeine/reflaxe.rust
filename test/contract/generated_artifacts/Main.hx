/**
 * Why: Structured Cargo metadata and metadata-owned Rust sources are generated-crate contracts.
 * What: Declares one dependency in two compatible pieces and owns both file and directory sources.
 * How: The snapshot proves deterministic feature union, dependency rendering, source copying, and
 * root module inclusion without relying on application-side raw Rust injection.
 */
@:rustCargo({name: "serde", version: "1", features: ["derive"]})
@:rustCargo({name: "serde", version: "1", features: ["alloc"], defaultFeatures: false})
@:rustCargo({name: "local_helper", version: "2", path: "../local-helper", "package": "local-helper-package", optional: false, defaultFeatures: true})
@:rustCargo({name: "git_branch", version: "3", git: "https://example.invalid/branch.git", branch: "next", optional: true})
@:rustCargo({name: "git_tag", git: "https://example.invalid/tag.git", tag: "v1"})
@:rustCargo({name: "git_rev", git: "https://example.invalid/rev.git", rev: "abc123"})
@:rustCargo({name: "git_split", git: "https://example.invalid/split.git"})
@:rustCargo({name: "git_split", branch: "stable"})
@:rustCargo({name: "empty_features", version: "1", features: []})
@:rustExtraSrc("native/artifact_helper.rs")
@:rustExtraSrcDir("native_dir")
class Main {
	static function main():Void {
		trace("generated artifact contract");
	}
}
