package supportcrateadmitted;

import rust.process.CurrentProcess;

#if support_crate_raw_cargo
@:rustCargo('opaque_support = "=1.0.0"')
#end
#if support_crate_structured_collision
@:rustCargo({name: "sample-support", version: "=1.0.0"})
#end
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/sample_support",
	unsafePolicy: "audited",
	targets: ["*"],
	dependencies: []
})
@:native("sample_support::Api")
extern class SampleSupportApi {
	public static function answer():Int;
}

final class Main {
	static function main():Void {
		if (SampleSupportApi.answer() != 42)
			CurrentProcess.exit(1);
	}
}
