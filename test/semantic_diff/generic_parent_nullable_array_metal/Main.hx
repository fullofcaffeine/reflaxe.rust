class Root<T> {
	public var xs:Array<Null<T>>;
	public function new() xs = [];
	public function add(x:Null<T>):Void xs.push(x);
	public function all():Array<Null<T>> return xs;
}
class Kid<U> extends Root<U> {
	public function new() { super(); }
	override public function add(x:Null<U>):Void { super.add(x); super.add(null); }
}
class P { public var n:Int; public function new(n:Int) this.n = n; }
class Main {
	static function main() {
		var k = new Kid<Int>(); k.add(1); Sys.println(k.all()); var r:Root<Int> = k; r.add(2); Sys.println(k.xs.length);
		var p = new Kid<P>(); p.add(new P(1)); Sys.println(p.all().length); var a:Root<Array<Int>> = new Kid<Array<Int>>(); a.add([1]); Sys.println(a.all().length);
	}
}
