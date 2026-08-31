package warmpublication;

import rust.process.CurrentProcess;

#if support_crate_enabled
#if support_crate_raw_cargo
@:rustCargo('opaque_support = "=1.0.0"')
#end
#if support_crate_structured_collision_forward
@:rustCargo({name: "foo-bar", version: "=1.0.0"})
@:rustCargo({name: "foo_bar", version: "=1.0.0"})
#end
#if support_crate_structured_collision_reverse
@:rustCargo({name: "foo_bar", version: "=1.0.0"})
@:rustCargo({name: "foo-bar", version: "=1.0.0"})
#end
#if support_crate_structured_non_collision
@:rustCargo({name: "foo-bar", version: "=1.0.0"})
@:rustCargo({name: "foo_baz", version: "=1.0.0"})
#end
#if support_crate_structured_hxrt_collision
@:rustCargo({name: "hxrt", version: "=1.0.0"})
#end
#if root_dependency_std
@:rustCargo({name: "std", "package": "fake-std", version: "=1.0.0"})
#elseif root_dependency_core
@:rustCargo({name: "core", "package": "fake-core", version: "=1.0.0"})
#elseif root_dependency_alloc
@:rustCargo({name: "alloc", "package": "fake-alloc", version: "=1.0.0"})
#elseif root_dependency_test
@:rustCargo({name: "test", "package": "fake-test", version: "=1.0.0"})
#elseif root_dependency_crate
@:rustCargo({name: "crate", "package": "fake-crate", version: "=1.0.0"})
#elseif root_dependency_self
@:rustCargo({name: "self", "package": "fake-self", version: "=1.0.0"})
#elseif root_dependency_super
@:rustCargo({name: "super", "package": "fake-super", version: "=1.0.0"})
#elseif root_dependency_serde_json
@:rustCargo({name: "serde_json", version: "=1.0.0"})
#end
#if support_crate_registry_key_binding
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/keyed_support",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: [
		{name: "cfg-if", version: "=1.0.4", defaultFeatures: false, features: []}
	]
})
#elseif support_crate_auto_target_open
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/auto_target_open",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: []
})
#elseif support_crate_registry_collision_forward
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/sample_support",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: [
		{name: "foo-bar", version: "=1.0.0", defaultFeatures: false, features: []},
		{name: "foo_bar", version: "=1.0.0", defaultFeatures: false, features: []}
	]
})
#elseif support_crate_registry_collision_reverse
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/sample_support",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: [
		{name: "foo_bar", version: "=1.0.0", defaultFeatures: false, features: []},
		{name: "foo-bar", version: "=1.0.0", defaultFeatures: false, features: []}
	]
})
#elseif support_dependency_std
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/sample_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "std", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_core
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/sample_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "core", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_alloc
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/sample_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "alloc", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_test
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/sample_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "test", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_crate
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/sample_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "crate", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_self
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/sample_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "self", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_super
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/sample_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "super", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_serde_json
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/serde_support", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "serde_json", version: "=1.0.0", defaultFeatures: false, features: []}]
})
#elseif support_dependency_cfg_if_wrong_version
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/cfg_wrong_version", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "cfg-if", version: "=1.0.3", defaultFeatures: false, features: []}]
})
#elseif support_dependency_cfg_if_wrong_features
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/cfg_wrong_features", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "cfg-if", version: "=1.0.4", defaultFeatures: false, features: ["bogus"]}]
})
#elseif support_dependency_cfg_if_default_features
@:rustSupportCrate({
	name: "sample_support", sourceRoot: "native/cfg_default_features", unsafePolicy: "forbid", targets: ["*"],
	dependencies: [{name: "cfg-if", version: "=1.0.4", defaultFeatures: true, features: []}]
})
#else
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/sample_support",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: []
})
#end
@:native("sample_support::Api")
extern class SampleSupportApi {
	public static function answer():Int;
}
#end

class Main {
	static function main():Void {
		#if support_crate_enabled
		if (SampleSupportApi.answer() != 42)
			CurrentProcess.exit(1);
		#end
	}
}
