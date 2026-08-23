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
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/sample_support",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: []
})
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
