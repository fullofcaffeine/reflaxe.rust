package reuse;

/** Declares the same crate name with another source root; the test makes `Main` use it. **/
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/conflicting_support",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: []
})
@:native("sample_support::Other")
extern class Conflict {
	public static function answer():Int;
}
