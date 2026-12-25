// The text of nested arrays held in generic values.
class Main {
	static function show<A>(a:A):String { var l = [a]; return Std.string(l) + Std.string(a) + " " + [l, l]; }
	static function pair<A, B>(a:A, b:B):Void->String return () -> "" + [a] + [[b]];
	static function untypedText(v:Dynamic):String return "" + v; // dynamic-usage-guard: allow text of any value
	static function main() {
		trace(show([1])); trace(show([[1.5]])); trace(show({a: 1})); trace(show(["x", null])); trace(show(true));
		trace(pair([1, 2], 2.5)());
		trace(untypedText([[1, 2], [3]])); trace(untypedText([["a"], []])); trace(untypedText([[[true]]]));
		trace(untypedText({grid: [[1, 0], [0, 1]]}.grid));
	}
}
