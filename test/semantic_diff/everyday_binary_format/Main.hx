import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.io.BytesInput;
import haxe.io.BytesOutput;
import haxe.io.Eof;
enum abstract Tag(Int) to Int { var TInt = 1; var TText = 2; var TList = 3; var TPair = 4;
	public static function of(value:Int):Null<Tag> return switch (value) { case 1: TInt; case 2: TText; case 3: TList; case 4: TPair; case _: null; } }
enum Value { VInt(n:Int); VText(s:String); VList(items:Array<Value>); VPair(first:Value, second:Value); }
class Writer { final out = new BytesOutput(); public function new() out.bigEndian = true;
	public function write(value:Value):Writer { switch (value) {
		case VInt(n): out.writeByte(TInt); out.writeInt32(n);
		case VText(s): out.writeByte(TText); var b = Bytes.ofString(s); out.writeUInt16(b.length); out.write(b);
		case VList(items): out.writeByte(TList); out.writeUInt16(items.length); for (i in items) write(i);
		case VPair(a, b): out.writeByte(TPair); write(a).write(b); } return this; }
	public function finish():Bytes return out.getBytes(); }
class Reader { final input:BytesInput; public function new(bytes:Bytes) { input = new BytesInput(bytes); input.bigEndian = true; }
	public function read():Value { var code = input.readByte(); return switch (Tag.of(code)) {
		case TInt: VInt(input.readInt32()); case TText: VText(input.readString(input.readUInt16()));
		case TList: VList([for (_ in 0...input.readUInt16()) read()]); case TPair: var a = read(); VPair(a, read());
		case null: throw 'bad tag $code at ${input.position - 1}'; } }
	public function readAll():Array<Value> { var out = []; try while (true) out.push(read()) catch (e:Eof) {} return out; } }
class Main {
	static function crc(data:Bytes):Int { var crc = 0xFFFF; for (i in 0...data.length) { crc ^= data.get(i) << 8; for (_ in 0...8) crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) & 0xFFFF : (crc << 1) & 0xFFFF; } return crc; }
	static function runs(data:Bytes):Bytes { var out = new BytesBuffer(), i = 0; while (i < data.length) { var n = 1; while (i + n < data.length && n < 255 && data.get(i + n) == data.get(i)) n++; out.addByte(n); out.addByte(data.get(i)); i += n; } return out.getBytes(); }
	static function main() {
		var tree = VList([VInt(-5), VText("héllo"), VPair(VText(""), VList([])), VInt(0x7FFFFFFF)]);
		var bytes = new Writer().write(tree).write(VInt(7)).finish();
		Sys.println(bytes.length + " " + bytes.toHex());
		Sys.println(StringTools.hex(crc(bytes), 4) + " " + haxe.crypto.Crc32.make(bytes) + " " + haxe.crypto.Base64.encode(bytes));
		var all = new Reader(bytes).readAll();
		for (v in all) Sys.println(v);
		Sys.println(Type.enumEq(all[0], tree));
		try new Reader(Bytes.ofHex("0109")).read() catch (e:Eof) Sys.println("eof") catch (e:String) Sys.println(e);
		try new Reader(Bytes.ofHex("09")).read() catch (e:Eof) Sys.println("eof") catch (e:String) Sys.println(e);
		var packed = runs(Bytes.ofString("aaaabbbcd"));
		Sys.println(packed.toHex() + " " + packed.sub(0, 2).compare(packed.sub(0, 2)));
		var copy = Bytes.alloc(6); copy.fill(0, 6, 0x2E); copy.blit(1, packed, 1, 3); Sys.println(copy.toHex() + " " + copy.getUInt16(1) + " " + copy.getInt32(0));
	}
}
