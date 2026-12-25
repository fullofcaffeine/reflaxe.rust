// Text adventure world: graph of rooms, items with behaviours, save and load through JSON.
import haxe.Json;

typedef SaveItem = {name:String, room:Null<String>, ?charges:Int};
typedef Save = {room:String, turns:Int, items:Array<SaveItem>, visited:Array<String>};

class Item { public final name:String; public var room:Null<String>; public function new(name, room) { this.name = name; this.room = room; }
	public function use(w:World):String return 'Nothing happens with the $name.';
	public function save():SaveItem return {name: name, room: room};
	public function load(s:SaveItem) room = s.room; }
class Lamp extends Item { var charges = 3; public function new(room) super("lamp", room);
	override function use(w:World) return charges-- > 0 ? 'The lamp lights the ${w.here.name}. ($charges left)' : { charges = 0; "The lamp is empty."; };
	override function save():SaveItem { var s = super.save(); s.charges = charges; return s; }
	override function load(s:SaveItem) { super.load(s); charges = s.charges ?? 0; } }
class Key extends Item { final opens:Exit; public function new(room, opens) { super("key", room); this.opens = opens; }
	override function use(w:World) { if (!w.here.exits.exists("north") || w.here.exits["north"] != opens) return super.use(w); opens.locked = false; return "Click."; } }
class Exit { public final to:String; public var locked:Bool; public function new(to, locked = false) { this.to = to; this.locked = locked; } }
class Room { public final name:String; public final exits:Map<String, Exit> = new Map(); public function new(name) this.name = name;
	public function link(dir:String, to:String, ?locked:Bool) { var e = new Exit(to, locked); exits.set(dir, e); return e; } }

class World {
	final rooms = new Map<String, Room>(); final items:Array<Item> = []; final visited:Array<String> = []; public var here(default, null):Room; public var turns = 0;
	public function new() {
		var hall = room("hall"), cellar = room("cellar"); room("garden").link("south", "hall");
		var gate = hall.link("north", "garden", true); hall.link("down", "cellar"); cellar.link("up", "hall");
		items.push(new Lamp("hall")); items.push(new Key("cellar", gate)); items.push(new Item("rose", "garden")); enter(hall);
	}
	function room(n:String) return rooms[n] = new Room(n);
	function enter(r:Room) { here = r; if (visited.indexOf(r.name) < 0) visited.push(r.name); }
	function find(n:String, inRoom:Null<String>):Null<Item> { for (i in items) if (i.name == n && i.room == inRoom) return i; return null; }
	public function run(cmd:String):String { turns++; return switch cmd.split(" ") {
		case ["go", d]: switch here.exits[d] { case null: "No way " + d + "."; case {locked: true}: "Locked."; case e: enter(rooms[e.to]); look(); }
		case ["take", n]: var i = find(n, here.name); i == null ? 'No $n here.' : { i.room = null; 'Taken: $n.'; }
		case ["drop", n]: switch find(n, null) { case null: "You have no " + n + "."; case i: i.room = here.name; "Dropped."; }
		case ["use", n]: find(n, null)?.use(this) ?? "You have no " + n + ".";
		case ["look"]: look();
		case _: turns--; 'What is "$cmd"?'; } }
	function look():String { var things = [for (i in items) if (i.room == here.name) i.name]; var ways = [for (d in here.exits.keys()) d]; ways.sort(Reflect.compare); return '${here.name}: ${things.length == 0 ? "empty" : things.join(", ")} (${ways.join(" ")})'; }
	public function save():String return Json.stringify(({room: here.name, turns: turns, items: [for (i in items) i.save()], visited: visited} : Save));
	public function load(text:String) { var s:Save = Json.parse(text); turns = s.turns; here = rooms[s.room]; visited.resize(0); for (v in s.visited) visited.push(v); for (k => i in s.items) items[k].load(i); }
}

class Main { static function main() {
	var w = new World(); for (c in ["look", "go north", "take lamp", "use lamp", "go down", "take key", "use key", "go up", "use key", "drop stone", "sing"]) Sys.println("> " + c + "\n" + w.run(c));
	var text = w.save(); var back:Save = Json.parse(text); Sys.println(back.items.length + " " + back.items[0].charges + " " + back.items[1].charges + " " + back.items[0].room + " " + back.visited.join("/"));
	for (c in ["use lamp", "use lamp", "use lamp", "go north", "take rose", "go west"]) Sys.println(w.run(c));
	w.load(text); Sys.println(w.turns + " " + w.run("look") + " " + w.run("use lamp"));
} }
