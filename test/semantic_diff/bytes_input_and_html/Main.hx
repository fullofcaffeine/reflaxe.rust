// BytesInput, checksums over BytesData and the html functions of StringTools (haxe_rust-p906.6).
import haxe.io.Bytes;
import haxe.io.BytesInput;
class Main {
	static function rest(i:haxe.io.Input):String return i.readAll().toString();
	static function main() {
		var bytes = Bytes.ofString("abcdefgh");
		var input = new BytesInput(bytes);
		Sys.println(input.readByte() + " " + input.readString(2) + " " + input.position + "/" + input.length);
		input.position = 6;
		var target = Bytes.alloc(5);
		target.fill(0, 5, "-".code);
		Sys.println(input.readBytes(target, 1, 4) + " " + target.toString());
		Sys.println(try "" + input.readByte() catch (e:haxe.io.Eof) "end");
		Sys.println(rest(new BytesInput(bytes, 2, 3)));
		Sys.println(try { new BytesInput(bytes, 5, 9); "none"; } catch (e:haxe.io.Error) Std.string(e));
		var lines = new BytesInput(Bytes.ofString("one\ntwo\n"));
		Sys.println(lines.readLine() + "|" + lines.readLine());
		var number = new BytesInput(Bytes.ofHex("0102030405"));
		number.bigEndian = true;
		Sys.println(number.readInt32() + " " + number.readInt8());
		Sys.println(haxe.crypto.Crc32.make(bytes) + " " + haxe.crypto.Adler32.make(bytes));
		Sys.println(StringTools.htmlEscape("<a href=\"x\">'&é</a>", true));
		Sys.println(StringTools.htmlUnescape("&lt;b&gt;&amp;&quot;&#039;"));
	}
}
