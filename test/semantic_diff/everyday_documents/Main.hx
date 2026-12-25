// XML and JSON documents: building, reading, changing, and converting between them with typed values.
import haxe.Json;
typedef Feed = {title:String, entries:Array<Entry>, ?next:String};
typedef Entry = {id:Int, name:String, tags:Array<String>, ?score:Float};
class Main {
	static function toXml(feed:Feed):Xml {
		var root = Xml.createElement("feed");
		root.set("title", feed.title);
		for (e in feed.entries) {
			var node = Xml.createElement("entry");
			node.set("id", Std.string(e.id));
			node.addChild(Xml.createPCData(e.name));
			for (t in e.tags) { var tag = Xml.createElement("tag"); tag.addChild(Xml.createPCData(t)); node.addChild(tag); }
			root.addChild(node);
		}
		return root;
	}
	static function fromXml(xml:Xml):Feed {
		return {title: xml.get("title"), entries: [for (n in xml.elementsNamed("entry")) {id: Std.parseInt(n.get("id")), name: n.firstChild().nodeValue, tags: [for (t in n.elementsNamed("tag")) t.firstChild().nodeValue]}]};
	}
	static function main() {
		var text = '{"title":"News & more","entries":[{"id":1,"name":"a<b","tags":["x","y"],"score":2.5},{"id":2,"name":"c","tags":[]}]}';
		var feed:Feed = Json.parse(text);
		Sys.println(feed.entries.length + " " + feed.entries[0].score + " " + feed.entries[1].score + " " + feed.next);
		var xml = toXml(feed);
		Sys.println(xml.toString());
		var back = fromXml(Xml.parse(xml.toString()).firstElement());
		Sys.println(back.title + " " + back.entries[0].name + " " + back.entries[0].tags.join("|") + " " + back.entries[1].tags.length);
		for (n in xml.elements()) if (n.get("id") == "1") n.set("seen", "yes");
		Sys.println([for (n in xml.elements()) n.exists("seen")]);
		Sys.println([for (a in xml.firstElement().attributes()) a].length);
		xml.removeChild(xml.firstElement());
		Sys.println(xml);
		Sys.println(Json.stringify([1, 2.5, 3]) + Json.stringify({a: "q\"\n"}) + Json.stringify((null : Null<String>)));
		Sys.println(Json.stringify([{a: 1}], null, "  "));
		var doc = Xml.parse("<?xml version='1.0'?><!-- hi --><a><b/>t<![CDATA[<raw>]]></a>");
		for (n in doc) Sys.print(n.nodeType + " ");
		Sys.println([for (n in doc.firstElement()) n.nodeType.toString()]);
		try { Xml.parse("<a><b></a>"); } catch (e:haxe.xml.Parser.XmlParserException) { Sys.println("bad xml at " + e.lineNumber); }
		try { Json.parse("{\"a\":}"); } catch (e) { Sys.println("bad json"); }
	}
}
