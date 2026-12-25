package reflaxe.rust;

import reflaxe.rust.analyze.HxrtFeatureAnalyzer.HxrtFeatureReason;
import reflaxe.rust.ast.RustAST.RustGenericBound;
import reflaxe.rust.ast.RustAST.RustPath;

/** The values of `-D rust_thread_model`. **/
enum abstract ThreadModelName(String) to String {
	/** Objects have atomic counters and locks, so threads can share them. **/
	var Shared = "shared";

	/** Objects have plain counters and borrow flags, and stay on one thread. **/
	var Single = "single";
}

/**
	Which form of the runtime a program uses.

	Why
	- A lock for each object access costs more than most of the accesses. A program that never starts a
	  thread does not need it (haxe_rust-ku0w).

	What
	- `Shared` is the default. `-D rust_thread_model=single` asks for the form without locks.
	- `obstacle(...)` tells why a program cannot have the single form.

	How
	- In the single form, generated types and bounds do not say `Send + Sync`, static variables live in
	  thread-local storage, and `hxrt` is built with its `single_thread` feature.
	- Rust proves the choice. Nothing in the single form can go to another thread, and there is no `unsafe`,
	  so a program that needs threads after all does not compile.
	- That proof does not cover static variables. Each thread would silently have its own. Rust text that the
	  compiler did not write, and Cargo's tests, can call Haxe code on another thread, so they are obstacles.
**/
class ThreadModel {
	public static inline final DEFINE = "rust_thread_model";
	public static inline final FEATURE = "single_thread";

	static var current:ThreadModelName = Shared;

	/** Reads the define for this request. Returns what is wrong with it, or null. **/
	public static function configure(value:Null<String>, noHxrt:Bool):Null<String> {
		current = Shared;
		return switch (value) {
			case null | "shared": null;
			case "single" if (noHxrt): '`-D $DEFINE=single` selects a form of the hxrt runtime, so it cannot be combined with `-D rust_no_hxrt`.';
			case "single":
				current = Single;
				null;
			case other: '`-D $DEFINE` must be `shared` or `single`, not `$other`.';
		}
	}

	public static function isSingle():Bool
		return current == Single;

	/** The bounds of a value that threads may share: none in the single form. **/
	public static function shareBounds():Array<RustGenericBound>
		return isSingle() ? [] : [
			GenericTraitBound(RustPath.single("Send")),
			GenericTraitBound(RustPath.single("Sync"))
		];

	/** `bounds` as this form writes them. Framework metadata always states the shared form. **/
	public static function boundsForForm(bounds:Array<RustGenericBound>):Array<RustGenericBound>
		return !isSingle() ? bounds : bounds.filter(bound -> switch (bound) {
			case GenericTraitBound(path): var name = path.plainRelativeIdentifierName(); name != "Send" && name != "Sync";
			case _: true;
		});

	/** Why the program cannot have the single form, or null. **/
	public static function obstacle(reasons:Array<HxrtFeatureReason>, applicationRustFile:Null<String>, hasRustTests:Bool):Null<String> {
		for (reason in reasons)
			if (["thread", "async", "async_tokio", "net", "ssl"].contains(reason.feature) && reason.sourceKind != "dependency_edge")
				return '`${reason.source}` needs objects that threads can share';
		if (applicationRustFile != null)
			return 'the Rust file `$applicationRustFile` could run Haxe code on another thread, which would have its own static variables';
		if (hasRustTests)
			return "Cargo runs each `@:rustTest` on its own thread, which would have its own static variables";
		return null;
	}
}
