// Updates of elements of an untyped array, and DynamicAccess (haxe_rust-q2d0).
class Main {
	static function main() {
		var access:haxe.DynamicAccess<Int> = {a: 1, b: 2}; Sys.println(access.remove("a") + " " + access.remove("z") + " " + access.exists("a") + " " + access.keys().length); // dynamic-usage-guard: allow the test holds untyped values
		var list:Dynamic = [1, 2]; list[0] += 4; Sys.println(list[0]); list[1]++; list[0] -= 1; list[1] *= 3; var i = 1; list[i] += i; Sys.println(list); var words:Dynamic = ["a"]; words[0] += "b"; Sys.println(words); list[1] = 2; var x:Dynamic = list[1]; Sys.println(x); trace(list[0]); // dynamic-usage-guard: allow the test holds untyped values
		var u:Dynamic = "u"; var r = {a: u, b: u, c: [u, u]}; Sys.println(r.c.length); var n = {n: null}; Sys.println(n.n == null); // dynamic-usage-guard: allow the test holds untyped values
	}
}
