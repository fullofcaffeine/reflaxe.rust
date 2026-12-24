// Null<Int> used as an index, as a native argument and next to a Float (haxe_rust-4hho).
class Main {
	static function at(items:Array<String>, i:Null<Int>):String return items[i];
	static function main() {
		var ni:Null<Int> = 4; var nf:Null<Float> = 4.0; var none:Null<Int> = null; var f = 4.0;
		Sys.println((ni == 4.0) + " " + (4.0 == ni) + " " + (ni == f) + " " + (none == f) + " " + (ni != 4.5) + " " + (ni == nf) + " " + (none == nf) + " " + (nf == 4));
		var items = ["a", "b", "c"]; var one:Null<Int> = 1;
		Sys.println(items[one] + at(items, 2) + " " + "text".charAt(one) + "text".substr(one, 2) + "text".indexOf("t", one) + " " + "text".charCodeAt(one));
		items[one] = "z"; items.insert(one, "y"); Sys.println(items.join("") + items.slice(one).join("") + items.splice(one, one).join(""));
		var counts = [1, 2]; counts[one] += 5; counts[one]++; Sys.println(counts[one]);
		var b = haxe.io.Bytes.alloc(3); b.set(one, 7); Sys.println(b.get(one) + b.length);
		var map = [1 => "m"]; Sys.println(map[one] + map.get(one) + map.exists(one));
		Sys.println(Math.max(one, 2) + Math.floor(nf) + Std.int(nf) + StringTools.hex(ni, one) + String.fromCharCode(65 + one));
		for (i in 0...ni) Sys.print(i); Sys.println("");
	}
}
