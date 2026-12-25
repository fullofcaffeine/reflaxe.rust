typedef Config = {name:String, tags:Array<String>}
class Main {
	static function all<T>(text:String):Array<T> return haxe.Json.parse(text);
	static function load<T>(text:String):T return haxe.Json.parse(text);
	static function first<T>(text:String):T return all(text)[0];
	static function outer<T>(text:String):Array<T> return all(text);
	static function same<T>(a:Array<T>):Array<T> return a;
	static function attempt(name:String, run:Void->Void) try run() catch (e:haxe.Exception) Sys.println("ERR " + name + " " + e.message);
	static function main() {
		attempt("ni", () -> { var ni:Array<Null<Int>> = all("[1,null,3]"); Sys.println(ni[1] == null); Sys.println(ni[2]); });
		attempt("nf", () -> { var nf:Array<Null<Float>> = all("[1.5,null,3]"); Sys.println(nf[1] == null); Sys.println(nf[2] + nf[0]); });
		attempt("ns", () -> { var ns:Array<Null<String>> = all('["a",null]'); Sys.println(ns[1] == null); Sys.println(ns[0]); });
		attempt("deep", () -> { var deep:Array<Array<Array<Int>>> = all("[[[1,2]],[]]"); Sys.println(deep[0][0][1]); Sys.println(deep[1].length); });
		attempt("words", () -> { var w:Array<Array<Array<String>>> = all('[[["x","y"]],[]]'); Sys.println(w[0][0].join("+")); });
		attempt("one", () -> { var c:Config = load('{"name":"c","tags":["t"]}'); Sys.println(c.name + c.tags[0]); });
		attempt("cfgs", () -> { var cfgs:Array<Config> = all('[{"name":"c","tags":["t"]}]'); Sys.println(cfgs[0].name + cfgs[0].tags[0]); });
		attempt("outer", () -> { var cfgs:Array<Config> = outer('[{"name":"o","tags":["p","q"]}]'); cfgs[0].tags.push("r"); Sys.println(cfgs[0].tags.join(",")); });
		attempt("grid", () -> { var g:Array<Array<Config>> = all('[[{"name":"g","tags":["h"]}],[]]'); Sys.println(g[0][0].tags[0] + g[1].length); });
		attempt("first", () -> { var c:Config = first('[{"name":"f","tags":["u"]}]'); Sys.println(c.tags[0]); });
		attempt("same", () -> { var list:Array<Config> = [{name: "s", tags: ["v"]}]; Sys.println(same(list) == list); Sys.println(same(list)[0].tags[0]); });
		attempt("inline", () -> { var c = (load('{"name":"c","tags":["t"]}') : Config); Sys.println(c.tags.length); });
	}
}
