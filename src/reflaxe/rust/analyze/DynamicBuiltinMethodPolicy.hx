package reflaxe.rust.analyze;

/**
	The closed set of `String` method names that a call on a `Dynamic` receiver may dispatch at run time.

	Why
	- `d.toUpperCase()` on a `Dynamic` that holds a string (for example a `Json.parse` field) must run the
	  String method, but only the run-time payload says whether the receiver is a string. The compiler
	  emits a run-time check for these names and boxes the call's arguments to `Dynamic` for
	  `hxrt::dynamic::call_string_method`.
	- Boxing a user value into `Dynamic` must consume a decision that the representation analysis saved.
	  The analysis and the lowering therefore ask this one question, so every boxed argument has exactly
	  one saved decision and no saved decision goes unused (haxe_rust-i39e).

	What
	- The ten Haxe `String` instance methods. `length` is a field, answered by `hxrt::dynamic::field_get`.
**/
class DynamicBuiltinMethodPolicy {
	static final STRING_METHODS:Array<String> = [
		"charAt", "charCodeAt", "indexOf", "lastIndexOf", "split", "substr", "substring", "toLowerCase", "toString", "toUpperCase"
	];

	public static function isStringMethod(name:String):Bool {
		return name != null && STRING_METHODS.indexOf(name) >= 0;
	}
}
