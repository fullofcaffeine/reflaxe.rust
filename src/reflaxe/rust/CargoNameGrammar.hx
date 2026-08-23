package reflaxe.rust;

#if (macro || reflaxe_runtime)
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
	- Call `crateIdentity` only after validation to compare the identifier that Rust code observes.
	- More specific owners can impose a smaller grammar, such as a Rust identifier for a support crate.
**/
final class CargoNameGrammar {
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
}
#end
