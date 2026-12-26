// A small parser, visitors, a cache with object keys, bytes and collections.
import haxe.io.Bytes; import haxe.io.BytesBuffer; import haxe.crypto.Md5; import haxe.crypto.Base64; import haxe.ds.StringMap; import haxe.ds.GenericStack; import haxe.ds.IntMap;
typedef Row = {id:Int, name:String, ?score:Float, tags:Array<String>};
enum abstract Level(Int) from Int to Int { var Low = 1; var High = 5; public function label():String return switch (abstract) { case Low: "low"; case High: "high"; default: "l" + this; } }
interface Visitor<R> { function num(n:Float):R; function bin(op:String, l:Node, r:Node):R; }
abstract class Node { public abstract function accept<R>(v:Visitor<R>):R; }
class Num extends Node { final n:Float; public function new(n) this.n = n; public function accept<R>(v:Visitor<R>):R return v.num(n); }
class Bin extends Node { final op:String; final l:Node; final r:Node; public function new(op, l, r) { this.op = op; this.l = l; this.r = r; } public function accept<R>(v:Visitor<R>):R return v.bin(op, l, r); }
class Eval implements Visitor<Float> { public function new() {} public function num(n:Float) return n; public function bin(op:String, l:Node, r:Node):Float { var a = l.accept(this), b = r.accept(this); return switch op { case "+": a + b; case "*": a * b; case "/" if (b == 0): throw "div by zero"; case "/": a / b; case _: Math.NaN; } } }
class Show implements Visitor<String> { public function new() {} public function num(n:Float) return "" + n; public function bin(op:String, l:Node, r:Node) return '(${l.accept(this)} $op ${r.accept(this)})'; }
class Parser { final s:String; var i = 0; public function new(s:String) this.s = s; function peek():Int return i < s.length ? s.charCodeAt(i) : -1; function ws() while (peek() == " ".code) i++;
	public function expr():Node { var l = term(); ws(); while (peek() == "+".code) { i++; l = new Bin("+", l, term()); ws(); } return l; }
	function term():Node { var l = atom(); ws(); while (peek() == "*".code || peek() == "/".code) { var op = s.charAt(i++); l = new Bin(op, l, atom()); ws(); } return l; }
	function atom():Node { ws(); if (peek() == "(".code) { i++; var e = expr(); ws(); if (peek() != ")".code) throw 'expected ) at $i'; i++; return e; } var from = i; while (peek() >= "0".code && peek() <= "9".code || peek() == ".".code) i++; if (from == i) throw 'unexpected at $i'; return new Num(Std.parseFloat(s.substring(from, i))); } }
class Cache<K:{}, V> { final m = new haxe.ds.ObjectMap<K, V>(); public var hits = 0; final make:K->V; public function new(make:K->V) this.make = make; public function get(k:K):V { if (m.exists(k)) { hits++; return m.get(k); } var v = make(k); m.set(k, v); return v; } }
class Key { public final n:Int; public function new(n) this.n = n; }
class Main {
	static function run(t:String):String return try { var e = new Parser(t).expr(); e.accept(new Show()) + " = " + e.accept(new Eval()); } catch (m:String) "error: " + m;
	static function parse(line:String):Row { var p = line.split(","); return {id: Std.parseInt(p[0]), name: p[1], score: p.length > 2 && p[2] != "" ? Std.parseFloat(p[2]) : null, tags: p.slice(3)}; }
	static function main() {
		for (t in ["1 + 2 * 3", "(1+2)*3 / 4", "1/0", "2 * (3", "", "1.5*4"]) Sys.println(run(t));
		var rows = [for (l in ["1,ann,2.5,a,b", "2,bob,,c", "3,cy,9"]) parse(l)];
		for (r in rows) Sys.println(r.id + r.name + (r.score == null ? "-" : "" + r.score) + r.tags.length);
		var best = rows[0]; for (r in rows) if (r.score != null && (best.score == null || r.score > best.score)) best = r; Sys.println(best.name);
		var lv:Level = 5; Sys.println(lv.label() + (Low : Level).label() + (3 : Level).label());
		var c = new Cache((k:Key) -> "v" + k.n); var k = new Key(1); Sys.println(c.get(k) + c.get(k) + c.get(new Key(1)) + c.hits);
		var bb = new BytesBuffer(); bb.addByte(1); bb.addString("héy"); bb.addInt32(258); var b = bb.getBytes(); Sys.println(b.length + " " + b.toHex() + " " + b.getInt32(b.length - 4)); Sys.println(Base64.encode(b) + " " + Md5.encode("abc")); Sys.println(Base64.decode("aGk=").toString());
		var st = new GenericStack<Int>(); for (i in 0...4) st.add(i); st.pop(); st.remove(1); Sys.println([for (x in st) x]);
		var im = [3 => "c", 1 => "a"]; im[2] = "b"; im.remove(3); var ks = [for (q in im.keys()) q]; ks.sort((x, y) -> x - y); Sys.println(ks);
		var x:haxe.Int64 = haxe.Int64.make(1, 2); x = x * 3 + 1; Sys.println(haxe.Int64.toStr(x)); Sys.println("%" + StringTools.hex(255, 4) + StringTools.urlEncode("a b&c") + StringTools.htmlEscape("<a>"));
		var fs = [for (i in 0...3) () -> i * i]; Sys.println(fs.map(f -> f())); var s = 0; for (i in 0...5) { if (i == 3) continue; s += i; } do s-- while (s > 4); Sys.println(s); Sys.println([1, 2, 3, 4].filter(n -> n & 1 == 0).concat([9]).indexOf(9) + " " + "abc".charCodeAt(9) + " " + "x".indexOf("y"));
	}
}
