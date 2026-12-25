// The arguments of a Bytes method can read or change the same bytes.
import haxe.io.Bytes;
class Cursor { public final data:Bytes; public var at = 0; public function new(data:Bytes) this.data = data;
	public function next():Int { data.set(at, data.get(at) + 1); return at++; } }
class Main {
	static function xor(data:Bytes, key:Int):Bytes { for (i in 0...data.length) data.set(i, data.get(i) ^ key); return data; }
	static function reverse(data:Bytes) { var last = data.length - 1; for (i in 0...data.length >> 1) { var kept = data.get(i); data.set(i, data.get(last - i)); data.set(last - i, kept); } }
	static function main() {
		var b = Bytes.ofString("hello");
		Sys.println(xor(b, 7).toHex()); Sys.println(xor(b, 7).toString());
		reverse(b); Sys.println(b.toString());
		b.set(b.length - 1, b.get(b.get(0) - b.get(0)) + b.length); Sys.println(b.toString());
		var c = new Cursor(Bytes.ofString("aaaa"));
		Sys.println(c.data.get(c.next()) + " " + c.data.getString(c.next(), c.next()) + " " + c.data.sub(0, c.next()).toString());
		Sys.println(c.data.toString());
		var copy = Bytes.alloc(4); for (i in 0...4) copy.set(i, c.data.get(3 - i)); Sys.println(copy.toString());
		b.fill(0, b.get(1) - b.get(1) + 2, b.get(0)); b.blit(b.get(0) - b.get(0), b, 1, 2); b.setUInt16(0, b.getUInt16(1)); Sys.println(b.toHex());
	}
}
