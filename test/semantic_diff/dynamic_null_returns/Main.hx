/**
	`Array<T>.pop()` and `shift()` return `Option<T>` in Rust. On an `Array<Dynamic>` the result is a
	Dynamic, and an empty array gives a Dynamic null (haxe_rust-v8zd).
**/
class Main {
	static function main() {
		var stack:Array<Dynamic> = [3, "four"]; // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		var top:Dynamic = stack.pop(); // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		var next:Null<Dynamic> = stack.pop(); // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		var empty:Dynamic = stack.pop(); // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		Sys.println("pop " + top + " " + next + " " + empty + " " + (empty == null));
		var queue:Array<Dynamic> = [1.5]; // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		var first:Dynamic = queue.shift(); // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		var none:Dynamic = queue.shift(); // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		Sys.println("shift " + first + " " + none + " " + (none == null));
		var parsed:Array<Dynamic> = haxe.Json.parse('[{"n": 1}, {"n": 2}]'); // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		var last:Dynamic = parsed.pop(); // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		Sys.println("json " + last.n + " " + parsed.length + " " + parsed.shift().n);
		var values:Array<Dynamic> = []; // dynamic-usage-guard: allow fixture for pop and shift on Array<Dynamic>
		values.push(stack.pop());
		Sys.println("passed " + values[0] + " " + values.length);
	}
}
