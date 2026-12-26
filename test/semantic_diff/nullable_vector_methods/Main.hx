import haxe.ds.Vector;
abstract Bag<T>(Array<T>) {
	public function new(a:Array<T>) this = a;
	public function all():Array<T> return this.copy();
	public function first():T return this[0];
	public function put(v:T):Void this.push(v);
	public function size():Int return this.length;
}
class Main {
	static function show(a:Array<Null<Float>>):String return [for (x in a) x == null ? "none" : "" + x].join(",");
	static function main() {
		var v = new Vector<Null<Float>>(3);
		v[0] = 1.5;
		v[1] = null;
		v[2] = 2.5;
		Sys.println(show(v.toArray()));
		var c:Vector<Null<Float>> = v.copy();
		c[1] = 4.25;
		Sys.println(show(c.toArray()) + " " + show(v.toArray()));
		var whole:Vector<Float> = new Vector(2);
		whole[0] = 0.5;
		whole[1] = 1.5;
		Sys.println(whole.toArray().join(","));
		var b = new Bag<Null<Float>>([1.5, null]);
		b.put(null);
		b.put(2.5);
		Sys.println(show(b.all()) + " " + b.size());
		var first = b.first();
		Sys.println(first == null ? "none" : "" + first);
		var w = Vector.fromArrayCopy(([7, null, 9] : Array<Null<Int>>));
		Sys.println(w.length + " " + (w[1] == null) + " " + w[2]);
	}
}
