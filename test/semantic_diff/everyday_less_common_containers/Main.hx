import haxe.ds.*;
import haxe.io.*;

// Less common containers and byte streams of the standard library.
enum Key { Num(n:Int); Name(s:String); Pair(a:Key, b:Key); }
class Node { public final id:Int; public function new(id) this.id = id; }
class Main {
	static function main() {
		var tree = new BalancedTree<String, Int>();
		for (i => w in ["m", "c", "x", "a", "e"]) tree.set(w, i);
		tree.remove("c"); Sys.println([for (k in tree.keys()) k + tree.get(k)].join(" ") + " " + tree.exists("c"));
		var byKey = new EnumValueMap<Key, String>();
		byKey.set(Num(1), "one"); byKey.set(Pair(Num(1), Name("z")), "pair"); byKey.set(Name("a"), "name"); byKey.set(Num(1), "uno");
		Sys.println(byKey.get(Num(1)) + byKey.get(Pair(Num(1), Name("z"))) + byKey.get(Name("q")) + Lambda.count(byKey));
		var nodes = [for (i in 0...3) new Node(i)], seen = new ObjectMap<Node, Int>();
		for (n in nodes) seen.set(n, n.id * 10);
		seen.remove(nodes[1]); Sys.println(seen.exists(nodes[1]) + " " + seen.get(nodes[2]) + " " + [for (n in seen.keys()) n.id].length);
		var stack = new GenericStack<Int>(); for (i in 0...4) stack.add(i); stack.remove(2);
		Sys.println(stack.pop() + " " + stack.first() + " " + [for (i in stack) i].join(","));
		var list = new List<String>(); list.add("b"); list.push("a"); list.add("c");
		Sys.println(list.join("-") + " " + list.length + " " + list.filter(s -> s != "b").map(s -> s + s).join(","));
		var vector = new Vector<Float>(3); vector[0] = 1.5; vector[2] = 2.5; Sys.println(vector.length + " " + (vector[0] + vector[2]));
		Vector.blit(Vector.fromArrayCopy([9.0, 8.0]), 0, vector, 1, 2); Sys.println(vector.toArray().join(" "));
		var out = new BytesOutput(); out.bigEndian = true;
		out.writeInt32(-5); out.writeUInt16(65000); out.writeByte(7); out.writeFloat(0.5); out.writeDouble(-2.25); out.writeString("héllo"); out.writeInt24(-3);
		var bytes = out.getBytes(); Sys.println(bytes.length + " " + bytes.toHex().substr(0, 20));
		var input = new BytesInput(bytes); input.bigEndian = true;
		Sys.println(input.readInt32() + " " + input.readUInt16() + " " + input.readByte() + " " + input.readFloat() + " " + input.readDouble() + " " + input.readString(6) + " " + input.readInt24());
		try { input.readByte(); Sys.println("no"); } catch (e:Eof) Sys.println("eof " + e);
		var lines = new StringInput("one\ntwo\r\nthree"); var n = 0;
		try while (true) { var l = lines.readLine(); n += l.length; Sys.print(l + ";"); } catch (e:Eof) Sys.println(" " + n);
		var buffer = new BytesBuffer(); buffer.addByte(65); buffer.addString("BC"); buffer.addInt32(1); buffer.add(Bytes.ofHex("ff00"));
		var joined = buffer.getBytes(); Sys.println(joined.toHex() + " " + joined.getString(0, 3) + " " + (joined.compare(Bytes.ofString("ABC")) > 0) );
		Sys.println(haxe.crypto.Base64.encode(joined) + " " + haxe.crypto.Md5.encode("abc") + " " + haxe.crypto.Crc32.make(joined));
	}
}
