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

	/** `Single` when nothing in the program could need `Shared`, else `Shared`. **/
	var Auto = "auto";
}

/**
	Which form of the runtime a program uses.

	Why
	- A lock for each object access costs more than most of the accesses. A program that never starts a
	  thread does not need it (haxe_rust-ku0w).

	What
	- `Shared` is the default. `-D rust_thread_model=single` asks for the form without locks, and `auto` takes it
	  when the program can have it.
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

	/** The program did not name a form, so `choose` picks one. **/
	public static var automatic(default, null):Bool = false;

	/** Reads the define for this request. Returns what is wrong with it, or null. **/
	public static function configure(value:Null<String>, noHxrt:Bool):Null<String> {
		current = Shared;
		automatic = value == Auto && !noHxrt;
		return switch (value) {
			case null | "shared" | "auto": null;
			case "single" if (noHxrt): '`-D $DEFINE=single` selects a form of the hxrt runtime, so it cannot be combined with `-D rust_no_hxrt`.';
			case "single":
				current = Single;
				null;
			case other: '`-D $DEFINE` must be `shared`, `single` or `auto`, not `$other`.';
		}
	}

	/**
		Picks the form of a program that leaves the choice to the compiler. Runs before any Rust is generated,
		because the form changes most declarations.
	**/
	public static function choose(obstacle:Null<String>):Void
		if (automatic)
			current = obstacle == null ? Single : Shared;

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

	/** The parts of the runtime that need objects which threads can share. **/
	static final SHARING_FEATURES = ["thread", "async", "async_tokio", "async_tokio_adapter", "net", "ssl"];

	/** Standard library modules that use a thread or a socket inside, so the program may name only these. **/
	static final INDIRECT_USERS = ["haxe.Timer", "haxe.MainLoop", "haxe.EntryPoint", "haxe.Http", "sys.Http"];

	/**
		Why the program cannot have the single form, or null.

		`modules` are the modules that the application uses, and `manualFeatures` the value of
		`-D rust_hxrt_features`.
	**/
	public static function obstacle(reasons:Array<HxrtFeatureReason>, modules:Array<String>, manualFeatures:Null<String>,
			applicationRustFile:Null<String>, hasRustTests:Bool):Null<String> {
		for (feature in (manualFeatures ?? "").split(","))
			if (SHARING_FEATURES.contains(StringTools.trim(feature)))
				return '`${StringTools.trim(feature)}` in `-D rust_hxrt_features` needs objects that threads can share';
		for (reason in reasons)
			if (SHARING_FEATURES.contains(reason.feature) && reason.sourceKind != "dependency_edge") {
				if (!StringTools.startsWith(reason.source, "hxrt."))
					return '`${reason.source}` needs objects that threads can share';
				// The program did not write this name: a standard library module uses it.
				for (user in INDIRECT_USERS)
					if (Lambda.exists(modules, module -> module == user || StringTools.startsWith(module, user + ".")))
						return '`$user` needs objects that threads can share';
				return "a standard library module that it uses needs objects that threads can share";
			}
		if (applicationRustFile != null)
			return 'the Rust file `$applicationRustFile` could run Haxe code on another thread, which would have its own static variables';
		if (hasRustTests)
			return "Cargo runs each `@:rustTest` on its own thread, which would have its own static variables";
		return null;
	}
}
