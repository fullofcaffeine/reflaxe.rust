// The text of nested arrays held in generic values.
class Main {
	static function show<A>(a:A):String { var l = [a]; return Std.string(l) + Std.string(a) + " " + [l, l]; }
	static function pair<A, B>(a:A, b:B):Void->String return () -> "" + [a] + [[b]];
	static function untypedText(v:Dynamic):String return "" + v; // dynamic-usage-guard: allow text of any value
	static function main() {
		Sys.println(show([1])); Sys.println(show([[1.5]])); Sys.println(show({a: 1})); Sys.println(show(["x", null])); Sys.println(show(true));
		Sys.println(pair([1, 2], 2.5)());
		Sys.println(untypedText([[1, 2], [3]])); Sys.println(untypedText([["a"], []])); Sys.println(untypedText([[[true]]]));
		Sys.println(untypedText({grid: [[1, 0], [0, 1]]}.grid));
	}
}
