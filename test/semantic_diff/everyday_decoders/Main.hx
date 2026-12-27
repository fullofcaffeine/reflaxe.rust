import haxe.ds.Option;
enum Json2 { JNull; JBool(b:Bool); JNum(n:Float); JText(s:String); JList(items:Array<Json2>); JObject(fields:Array<{key:String, value:Json2}>); }
class Decoder<T> {
	final run:Json2->Result<T>;
	public function new(run) this.run = run;
	public function decode(json:Json2):Result<T> return run(json);
	public function map<R>(f:T->R):Decoder<R> return new Decoder(json -> switch (run(json)) { case Good(value): Good(f(value)); case Bad(error): Bad(error); });
	public function andThen<R>(f:T->Decoder<R>):Decoder<R> return new Decoder(json -> switch (run(json)) { case Good(value): f(value).decode(json); case Bad(error): Bad(error); });
	public function or(other:Decoder<T>):Decoder<T> return new Decoder(json -> { var result = run(json); switch (result) { case Bad(_): other.decode(json); case _: result; } });
}
enum Result<T> { Good(value:T); Bad(error:String); }
class Decoders {
	public static final text = new Decoder<String>(json -> switch (json) { case JText(s): Good(s); case other: Bad("expected text, got " + name(other)); });
	public static final int = new Decoder<Int>(json -> switch (json) { case JNum(n) if (n == Std.int(n)): Good(Std.int(n)); case other: Bad("expected int, got " + name(other)); });
	public static function name(json:Json2):String return json.getName().substr(1).toLowerCase();
	public static function list<T>(item:Decoder<T>):Decoder<Array<T>> return new Decoder(json -> switch (json) {
		case JList(items):
			var out:Array<T> = [];
			for (i => one in items) switch (item.decode(one)) { case Good(value): out.push(value); case Bad(error): return Bad('[$i]: $error'); }
			Good(out);
		case other: Bad("expected list, got " + name(other)); });
	public static function field<T>(key:String, inner:Decoder<T>):Decoder<T> return new Decoder(json -> switch (json) {
		case JObject(fields):
			for (f in fields) if (f.key == key) { var result = inner.decode(f.value); return switch (result) { case Bad(error): Bad("." + key + ": " + error); case _: result; } }
			Bad('.$key: missing');
		case other: Bad("expected object, got " + name(other)); });
	public static function optional<T>(key:String, inner:Decoder<T>):Decoder<Option<T>> return new Decoder(json -> switch (field(key, inner).decode(json)) { case Good(v): Good(Some(v)); case Bad(e) if (StringTools.endsWith(e, "missing")): Good(None); case Bad(e): Bad(e); });
}
typedef User = { name:String, age:Int, nick:Option<String>, tags:Array<String> }
class Main {
	static final user:Decoder<User> = Decoders.field("name", Decoders.text).andThen(name -> Decoders.field("age", Decoders.int).andThen(age ->
		Decoders.optional("nick", Decoders.text).andThen(nick -> Decoders.field("tags", Decoders.list(Decoders.text)).map(tags -> {name: name, age: age, nick: nick, tags: tags}))));
	static function object(fields:Map<String, Json2>):Json2 { var keys = [for (k in fields.keys()) k]; keys.sort(Reflect.compare); return JObject([for (k in keys) {key: k, value: fields[k]}]); }
	static function show(json:Json2) Sys.println(switch (user.decode(json)) {
		case Good({name: n, nick: Some(nick), tags: []}): '$n aka $nick, no tags';
		case Good(u): u.name + " " + (u.age + 1) + " " + u.nick + " " + u.tags.join("/");
		case Bad(error): "error " + error; });
	static function main() {
		show(object(["name" => JText("Ada"), "age" => JNum(36), "tags" => JList([JText("math"), JText("code")])]));
		show(object(["name" => JText("Bob"), "age" => JNum(4), "nick" => JText("bo"), "tags" => JList([])]));
		show(object(["name" => JText("Cy"), "age" => JNum(4.5), "tags" => JList([])]));
		show(object(["name" => JText("Di"), "age" => JNum(5), "tags" => JList([JText("x"), JBool(true)])]));
		show(object(["age" => JNum(5)]));
		show(JList([JNull]));
		var either = Decoders.int.map(Std.string).or(Decoders.text);
		for (json in [JNum(3), JText("three"), JNull]) Sys.println(either.decode(json));
	}
}
