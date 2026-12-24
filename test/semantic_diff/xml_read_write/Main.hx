// Xml parsing, editing, printing and haxe.xml.Access (haxe_rust-p906.5).
class Main {
	static function main() {
		var doc = Xml.parse('<list kind="a&amp;b"><item id="1">one</item><item id="2"><!-- c --><![CDATA[x<y]]></item></list>');
		var list = doc.firstElement();
		Sys.println(list.nodeName + " " + list.get("kind") + " " + list.exists("none"));
		for (item in list.elementsNamed("item")) Sys.println(item.get("id") + ":" + item.firstChild());
		var extra = Xml.createElement("item");
		extra.set("id", "<3>");
		extra.addChild(Xml.createPCData("a < b"));
		list.addChild(extra);
		Sys.println(doc.toString());
		Sys.println(try { Xml.parse("<a><b></a>"); "parsed"; } catch (e:haxe.xml.Parser.XmlParserException) e.message + " " + e.lineNumber);
		var access = new haxe.xml.Access(list);
		Sys.println(access.att.kind + " " + [for (n in access.nodes.item) n.att.id].join(","));
	}
}
