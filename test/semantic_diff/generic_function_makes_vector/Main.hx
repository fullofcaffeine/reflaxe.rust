import haxe.ds.Vector;
class Main {
	static function fresh<T>(n:Int):Vector<T> return new Vector<T>(n);
	static function pair<T>():Array<Vector<T>> return [fresh(1), fresh(2)];
	static function main() {
		var vs:Vector<String> = fresh(2);
		vs[0] = "x";
		Sys.println(vs[0] + vs.length);
		var ds:Vector<Null<Float>> = fresh(3);
		ds[2] = 1.5;
		Sys.println(ds[0] + "," + ds[2]);
		var ps:Array<Vector<Array<Int>>> = pair();
		ps[1][0] = [7];
		Sys.println(ps[1][0][0] + ps[0].length);
	}
}
