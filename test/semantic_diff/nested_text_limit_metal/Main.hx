enum Link { End; Link(next:Link); Both(a:Link, b:Link); }
typedef Loop = {self:Null<Loop>};
class Chain { var n:Int; var next:Null<Chain>; public function new(n, ?next:Chain) { this.n = n; this.next = next; } public function toString():String return n + (next == null ? "" : ">" + next); }
class Main { static function main() {
	Sys.println([[[[[1, 2]]]]]); Sys.println([[[[[[1, 2]]]]]]); Sys.println([[[[["s"]]]]]); Sys.println([[[[[["s"], []]]]]]); Sys.println([[[[[1.5]]]]]);
	Sys.println(Link(Link(Link(Link(Link(End)))))); Sys.println(Link(Link(Link(Link(Link(Link(End))))))); Sys.println(Link(Link(Link(Link(Link(Both(End, Link(End))))))));
	Sys.println({a: {b: {c: {d: {e: 1}}}}}); Sys.println({a: {b: {c: {d: {e: {f: 1}}}}}});
	var loop:Loop = {self: null}; loop.self = loop; Sys.println(loop);
	var cyclic:Array<Dynamic> = []; cyclic.push(cyclic); Sys.println(cyclic); // dynamic-usage-guard: allow only an untyped array can contain itself
	cyclic.push(1); Sys.println("" + cyclic); Sys.println([cyclic.length]);
	var chain:Null<Chain> = null; for (i in 0...12) chain = new Chain(i, chain); Sys.println(chain); Sys.println([chain]); Sys.println([[[[1]]], [[[2]]]]);
	Sys.println([[[1]]].join("-")); Sys.println("" + [[[[[[1]]]]]].length);
} }
