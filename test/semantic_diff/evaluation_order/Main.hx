// Evaluation order and short-circuit in many expression kinds.
class P { public var x:Int; public var next:P; public function new(x, ?n:P) { this.x = x; next = n; } public function add(n:Int) { x += n; return this; } }
class Main {
	static var log:Array<String> = [];
	static function n<T>(s:String, v:T):T { log.push(s); return v; }
	static function out(v:Any) { Sys.println(log.join(" ") + " => " + v); log = []; }
	static function three(a:Int, b:Int, c:Int) return a * 100 + b * 10 + c;
	static function main() {
		out(three(n("a", 1), n("b", 2), n("c", 3)));
		out(n("l", false) && n("r", true)); out(n("l", true) || n("r", false));
		out([n("1", 1), n("2", 2)].length); out({b: n("b", 1), a: n("a", 2)}.a);
		var i = 1; out(three(i++, i++, i)); out(i + i++ + i); out(i++ + three(i, i--, i));
		var p = new P(1, new P(2)); out(n("t", p).add(n("arg", 5)).x);
		p.next.x = n("v", 4); out(p.next.x); out(n("p", p).next.x += n("v", 3));
		var arr = [1, 2, 3]; out(arr[n("i", 0)] += arr[n("j", 1)]); out(arr[arr[0] - 2] = n("v", 9)); out(arr.toString());
		var s = "a"; s += n("s", "b") + n("t", "c"); out(s); out('${n("x", 1)}-${n("y", 2)}');
		out(n("c", true) ? n("then", 1) : n("else", 2)); var t = n("x", 5) - n("y", 3) * n("z", 2); out(t);
		var x = 10; x -= x-- - --x; out(x); var y = 2; y *= y + (y = 5); out(y); var z = 3; z = z + (z = 4) * z; out(z);
		out((n("a", 7) : Int) & n("b", 3) | n("c", 8)); var nul:Null<Int> = null; out(nul ?? n("d", 6)); out(n("k", nul) ?? n("e", 7));
	}
}
