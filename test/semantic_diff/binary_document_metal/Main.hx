import haxe.io.Bytes; import haxe.io.BytesBuffer; import haxe.io.BytesInput; import haxe.io.BytesOutput; import haxe.io.Eof; import haxe.crypto.Crc32; import haxe.crypto.Base64;
enum Value { VNull; VBool(b:Bool); VInt(i:Int); VText(s:String); VList(l:Array<Value>); VMap(m:Array<{k:String, v:Value}>); }
class Writer { final out = new BytesOutput(); public function new() out.bigEndian = true;
	public function value(v:Value):Writer { switch (v) { case VNull: out.writeByte(0); case VBool(b): out.writeByte(b ? 2 : 1); case VInt(i) if (i >= -128 && i < 128): out.writeByte(3); out.writeInt8(i); case VInt(i): out.writeByte(4); out.writeInt32(i); case VText(s): out.writeByte(5); var b = Bytes.ofString(s); size(b.length); out.write(b); case VList(l): out.writeByte(6); size(l.length); for (x in l) value(x); case VMap(m): out.writeByte(7); size(m.length); for (e in m) { value(VText(e.k)); value(e.v); } } return this; }
	function size(n:Int) { while (n >= 0x80) { out.writeByte((n & 0x7f) | 0x80); n >>>= 7; } out.writeByte(n); }
	public function finish():Bytes { var body = out.getBytes(); var all = new BytesBuffer(); all.addString("PK"); all.addInt32(Crc32.make(body)); all.add(body); return all.getBytes(); } }
class Reader { final input:BytesInput; public function new(b:Bytes) { if (b.getString(0, 2) != "PK") throw "bad header"; var body = b.sub(6, b.length - 6); if (Crc32.make(body) != b.getInt32(2)) throw "bad checksum"; input = new BytesInput(body); input.bigEndian = true; }
	function size():Int { var n = 0, shift = 0; while (true) { var b = input.readByte(); n |= (b & 0x7f) << shift; if (b < 0x80) return n; shift += 7; } }
	public function value():Value return switch (input.readByte()) { case 0: VNull; case 1: VBool(false); case 2: VBool(true); case 3: VInt(input.readInt8()); case 4: VInt(input.readInt32()); case 5: VText(input.readString(size())); case 6: VList([for (_ in 0...size()) value()]); case 7: VMap([for (_ in 0...size()) { k: switch (value()) { case VText(s): s; case _: throw "key"; }, v: value() }]); case t: throw 'type $t'; } }
class Main {
	static function show(v:Value):String return switch (v) { case VNull: "null"; case VBool(b): '$b'; case VInt(i): '$i'; case VText(s): '"$s"'; case VList(l): "[" + l.map(show).join(", ") + "]"; case VMap(m): "{" + [for (e in m) e.k + ": " + show(e.v)].join(", ") + "}"; }
	static function main() {
		var long = [for (i in 0...200) VInt(i * i - 5000)];
		var doc = VMap([{k: "name", v: VText("Zoë ☃")}, {k: "on", v: VBool(true)}, {k: "n", v: VList([VInt(-1), VInt(70000), VInt(-2147483648), VNull])}, {k: "long", v: VList(long)}]);
		var b = new Writer().value(doc).finish(); Sys.println(b.length + " " + Base64.encode(b.sub(0, 30)) + " " + b.sub(0, 8).toHex());
		var back = new Reader(b).value(); Sys.println(show(back) == show(doc)); Sys.println(show(back).substr(0, 80));
		b.set(20, b.get(20) ^ 1); try new Reader(b) catch (e:String) Sys.println(e);
		var cut = new BytesInput(Bytes.ofHex("0102")); try { cut.readInt32(); } catch (e:Eof) Sys.println("eof " + e);
		var f = new BytesOutput(); f.writeDouble(1.5); f.writeFloat(-0.25); f.writeUInt16(65535); f.writeInt24(-3); var i = new BytesInput(f.getBytes()); Sys.println([i.readDouble(), i.readFloat(), i.readUInt16(), i.readInt24()].join(" ") + " " + i.position + "/" + i.length);
		var lines = new BytesInput(Bytes.ofString("one\r\ntwo\n\nlast")); try while (true) Sys.println("<" + lines.readLine() + ">") catch (_:Eof) {} Sys.println(new BytesInput(Bytes.ofString("a;b;c")).readUntil(";".code));
	}
}
