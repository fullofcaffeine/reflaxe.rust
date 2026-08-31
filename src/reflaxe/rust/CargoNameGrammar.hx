package reflaxe.rust;

#if (macro || reflaxe_runtime)
import reflaxe.rust.naming.RustNaming;

/**
	Carries one authored name and its plain-language owner in a generated Cargo namespace.

	Why / What / How
	- Collision diagnostics must identify both entries that Cargo maps to one Rust crate name.
	- This record keeps the validated name beside the declaration or compiler entry that owns it.
	- Namespace planners construct these records before `CargoNameGrammar` sorts and compares them.
**/
typedef CargoNameOwner = {
	var name:String;
	var owner:String;
}

/**
	Describes the first stable collision in one normalized Rust crate namespace.

	Why / What / How
	- Callers need the normalized identity and both authored owners for one complete diagnostic.
	- This record keeps those three facts together without exposing the comparison map.
	- `firstCrateIdentityConflict` returns it after sorting the input owners.
**/
typedef CargoNameIdentityConflict = {
	var identity:String;
	var first:CargoNameOwner;
	var second:CargoNameOwner;
}

/**
	Owns the closed Cargo package-name grammar used by generated projects.

	Why
	- Cargo package names become manifest keys, package selectors, and normalized Rust crate identifiers.
	- Separate validators can accept different spellings and miss collisions such as `foo-bar` and `foo_bar`.

	What
	- Accepts 1 to 64 lowercase ASCII characters.
	- Requires an ASCII letter first and an ASCII letter or digit last.
	- Permits lowercase letters, digits, `-`, and `_` between those boundaries.

	How
	- Call `isValid` before a name reaches Cargo text or project collision checks.
	- Call `crateIdentity` only after validation to choose and compare the compiler-owned dependency
	  key. Generated registry entries must emit that key with an explicit authored package selector;
	  an upstream package can declare a different Rust library name.
	- More specific owners can impose a smaller grammar, such as a Rust identifier for a support crate.
**/
final class CargoNameGrammar {
	static final IMPLICIT_CRATE_ROOTS:Array<String> = ["alloc", "core", "std", "test"];

	public static function isValid(value:String):Bool {
		if (value == null || value.length == 0 || value.length > 64)
			return false;
		for (index in 0...value.length) {
			var code = StringTools.fastCodeAt(value, index);
			var lower = code >= "a".code && code <= "z".code;
			var digit = code >= "0".code && code <= "9".code;
			if (!lower && !digit && code != "_".code && code != "-".code)
				return false;
			if (index == 0 && !lower)
				return false;
		}
		var last = StringTools.fastCodeAt(value, value.length - 1);
		return (last >= "a".code && last <= "z".code) || (last >= "0".code && last <= "9".code);
	}

	public static function crateIdentity(value:String):String {
		return value.split("-").join("_");
	}

	/**
		Reports whether an authored Cargo dependency name is safe as a Rust-visible crate key.

		Why
		- Generated code uses roots such as `std::` without knowing about application dependencies.
		- Cargo dependency aliases can otherwise replace those roots, even when `package` selects a
		  differently named registry package.

		What
		- Requires the closed Cargo package grammar, then checks the normalized Rust crate identity.
		- Rejects Rust keywords and the compiler/sysroot-owned `alloc`, `core`, `std`, and `test` roots.

		How
		- Both structured `@:rustCargo` entries and support-crate registry dependencies call this before
		  output registration or native helper execution.
		- `package` selectors use `isValid` instead because they identify a Cargo package, not a Rust path.
	**/
	public static function isValidDependencyKey(value:String):Bool {
		if (!isValid(value))
			return false;
		var identity = crateIdentity(value);
		return !RustNaming.isRustKeyword(identity) && IMPLICIT_CRATE_ROOTS.indexOf(identity) < 0;
	}

	/** Returns a copy of the Rust crate roots that generated dependency namespaces cannot own. */
	public static function implicitCrateRoots():Array<String> {
		return IMPLICIT_CRATE_ROOTS.copy();
	}

	/**
		Finds the first duplicate Rust crate identity in one Cargo namespace.

		Why
		- The compiler changes `-` to `_` when it creates the exact Rust-visible dependency key.
		- Pairwise checks can miss an owner when a generated table combines compiler and user entries.

		What
		- Returns the first two owners of one normalized identity, or `null` when all owners are unique.

		How
		- Sorts copied owner records by authored name and owner description.
		- The sort makes diagnostics independent of metadata and module discovery order.
	**/
	public static function firstCrateIdentityConflict(owners:Array<CargoNameOwner>):Null<CargoNameIdentityConflict> {
		var ordered = owners.copy();
		ordered.sort((left, right) -> {
			var byName = compareText(left.name, right.name);
			return byName != 0 ? byName : compareText(left.owner, right.owner);
		});
		var byIdentity:Map<String, CargoNameOwner> = [];
		for (current in ordered) {
			var identity = crateIdentity(current.name);
			var existing = byIdentity.get(identity);
			if (existing != null)
				return {identity: identity, first: existing, second: current};
			byIdentity.set(identity, current);
		}
		return null;
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
#end
