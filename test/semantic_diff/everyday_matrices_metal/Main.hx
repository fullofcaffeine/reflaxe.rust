// Matrices, vectors and numeric code with abstracts over arrays and operator overloads.
@:forward(length)
abstract Vec(Array<Float>) from Array<Float> {
	public inline function new(a) this = a;
	@:arrayAccess inline function get(i:Int):Float return this[i];
	@:arrayAccess inline function set(i:Int, v:Float):Float return this[i] = v;
	@:op(A + B) static function add(a:Vec, b:Vec):Vec return [for (i in 0...a.length) a[i] + b[i]];
	@:op(A * B) @:commutative static function scale(a:Vec, k:Float):Vec return [for (i in 0...a.length) a[i] * k];
	@:op(A * B) static function dot(a:Vec, b:Vec):Float { var s = 0.0; for (i in 0...a.length) s += a[i] * b[i]; return s; }
	@:op(-A) static function neg(a:Vec):Vec return a * -1;
	public function iterator() return this.iterator();
	@:to public function toString():String return "<" + this.map(v -> Std.string(Math.round(v * 100) / 100)).join(" ") + ">";
}

class Matrix {
	public final rows:Int; public final cols:Int; final data:haxe.ds.Vector<Float>;
	public function new(rows, cols, ?fill:(Int, Int) -> Float) {
		this.rows = rows; this.cols = cols; data = new haxe.ds.Vector(rows * cols);
		for (r in 0...rows) for (c in 0...cols) data[r * cols + c] = fill == null ? 0 : fill(r, c);
	}
	public inline function at(r:Int, c:Int) return data[r * cols + c];
	public inline function put(r:Int, c:Int, v:Float) data[r * cols + c] = v;
	public static function identity(n:Int) return new Matrix(n, n, (r, c) -> r == c ? 1 : 0);
	public function mul(o:Matrix):Matrix {
		if (cols != o.rows) throw 'shape ${rows}x$cols * ${o.rows}x${o.cols}';
		return new Matrix(rows, o.cols, (r, c) -> { var s = .0; for (k in 0...cols) s += at(r, k) * o.at(k, c); s; });
	}
	public function apply(v:Vec):Vec return [for (r in 0...rows) { var s = 0.0; for (c in 0...cols) s += at(r, c) * v[c]; s; }];
	public function transposed() return new Matrix(cols, rows, (r, c) -> at(c, r));
	public function pow(n:Int):Matrix return n == 0 ? identity(rows) : n % 2 == 1 ? mul(pow(n - 1)) : { var h = pow(n >> 1); h.mul(h); };
	public function solve(b:Vec):Null<Vec> {
		var m = [for (r in 0...rows) [for (c in 0...cols + 1) c < cols ? at(r, c) : b[r]]];
		for (i in 0...rows) {
			var p = i; for (r in i + 1...rows) if (Math.abs(m[r][i]) > Math.abs(m[p][i])) p = r;
			if (Math.abs(m[p][i]) < 1e-9) return null;
			var t = m[i]; m[i] = m[p]; m[p] = t;
			for (r in 0...rows) if (r != i) { var f = m[r][i] / m[i][i]; for (c in i...cols + 1) m[r][c] -= f * m[i][c]; }
		}
		return [for (i in 0...rows) m[i][cols] / m[i][i]];
	}
	public function toString() return [for (r in 0...rows) [for (c in 0...cols) Std.string(at(r, c))].join(",")].join(";");
}

class Main {
	static function main() {
		var a:Vec = [1.5, 2, 3], b = new Vec([4, 5, 6.25]);
		Sys.println(a + b); Sys.println(2 * a); Sys.println(a * b); Sys.println(-a);
		a[1] = 9.5; a[0] += 1; Sys.println((a : String) + a.length); var t = 0.0; for (x in a) t += x; Sys.println(t);
		var fib = new Matrix(2, 2, (r, c) -> r + c < 2 ? 1 : 0); Sys.println(fib.pow(30).at(0, 1)); Sys.println(fib.pow(5));
		var m = new Matrix(2, 3, (r, c) -> r * 3 + c + 1); Sys.println(m.mul(m.transposed())); Sys.println(m.apply([1, 0, 2]));
		try m.mul(m) catch (e:String) Sys.println(e);
		var s = new Matrix(3, 3, (r, c) -> [[2.0, 1, -1], [-3.0, -1, 2], [-2.0, 1, 2]][r][c]); Sys.println(s.solve([8, -11, -3]).toString());
		Sys.println(new Matrix(2, 2, (_, _) -> 1).solve([1, 2]) == null); m.put(1, 1, 7.5); Sys.println(m.toString());
	}
}
