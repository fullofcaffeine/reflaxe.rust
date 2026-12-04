package factslog;

/**
	Fixture for `test/scripts/facts-read-log.test.js`. Each define removes uses from `Main` or `Other` only;
	the test checks that every other class whose Rust changes shows a changed answer in its read log.

	- `facts_smaller`: no `Child` (Base's only subclass), no `factslog.tree.Leaf` (Tree's only child
	  module) and no `factslog.color.Mixer` (the only child module of enum `Color`).
	- `facts_no_access` (edits `Other`): nothing reads `Base`'s private `secret` from another class.
	- `facts_no_dynamic`: no field name is used on a `Dynamic`.
	- `facts_dynamic_other_name`: a `Dynamic` read uses a name that is not a field of `Base`.
**/
class Main {
	static function main():Void {
		var base = new Base(1);
		#if !facts_smaller
		base = new Child(2);
		trace(factslog.tree.Leaf.depth());
		trace(factslog.color.Mixer.mix(Red));
		#end
		trace(base.describe());
		trace(Other.peek(base));
		trace(Tree.size());
		trace(Color.Red);
		#if !facts_no_dynamic
		var value:Dynamic = base; // dynamic-usage-guard: allow the fixture records which field names are used on a Dynamic
		#if facts_dynamic_other_name
		trace(value.unknownName);
		#else
		trace(value.label);
		#end
		#end
	}
}
