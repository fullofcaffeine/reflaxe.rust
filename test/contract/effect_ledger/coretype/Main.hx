/**
	Program of `test/scripts/effect-ledger.test.js` whose units raise a warning while computing a cached
	value: `Opaque` has no Rust mapping, and the class-trait method slot of the overriding `get` methods
	converts their return types. Found by the Fable review of step 8d-3b. Every unit that meets a
	warning position must record it, in both class orders, and Haxe must show each position once.
**/
class Main {
	static function main() {
		var base:Base = new Leaf();
		base.get();
		var mid:Mid = new Leaf();
		mid.get();
		var leaf = new Leaf();
		leaf.get();
	}
}
