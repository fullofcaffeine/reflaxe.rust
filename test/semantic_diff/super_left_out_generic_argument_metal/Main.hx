class G<T> { public var v:T; public function new(v:T, ?alt:T) { this.v = alt == null ? v : alt; } }
class G1<T> extends G<Array<T>> { public function new(a:T) { super([a, a]); } }
class G6 extends G<Array<Int>> { public function new() { super([1]); } }
class G7 extends G<String> { public function new() { super("s"); } }
class G8 extends G<Array<Int>> {}
class Main {
  static function main() {
    Sys.println(new G7().v); Sys.println(new G8([2]).v); Sys.println(new G<Array<Int>>([3]).v);
    try Sys.println(new G6().v) catch (e:Dynamic) Sys.println("threw " + e); // dynamic-usage-guard: allow any thrown value is printed
    try Sys.println(new G1<Int>(1).v) catch (e:Dynamic) Sys.println("threw " + e); // dynamic-usage-guard: allow any thrown value is printed
  }
}
