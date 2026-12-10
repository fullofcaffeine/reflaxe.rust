package reuse;

/** Declares the support crate from its own module, so an edit of `Main` keeps its saved capture. **/
@:rustSupportCrate({
	name: "sample_support",
	sourceRoot: "native/sample_support",
	unsafePolicy: "forbid",
	targets: ["*"],
	dependencies: []
})
@:native("sample_support::Api")
extern class SampleApi {
	public static function answer():Int;
}
