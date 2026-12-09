/**
	Contract for inferred value structs (haxe_rust-bvhj): each class below has the shape of an inferred
	value struct (only `final` Int/Float fields, a straight-line constructor) but one use that could
	observe the difference between a copy and a shared reference. The compiler must keep each one an
	ordinary shared class, so the output stays equal to the Haxe interpreter. Each class has one reason,
	so a missed rejection shows up as a Rust build error or a different output line.

	Writes by index (`GapPoint`, `FieldGapPoint`, `EmptyGapPoint`, `OverwritePoint`) keep a class because
	a struct array cannot hold the `null` gap that Haxe creates past the end; `ShrinkPoint` shows that a
	read-modify-write stops being safe when an array of the class is shortened.

	Classes with enum fields (`Mood*`) would become Clone structs (haxe_rust-weqr); the same rules keep
	each one a shared class, and `MoodHolder` holds a rejected `MoodIdentity`. Classes that hold a String
	(`Contact`, `ChannelOnly` over an enum abstract over String, `Annotated` with a String enum payload, and
	`ContactHolder`, which holds one) stay shared in metal, where a String copy allocates; in portable they
	are Clone structs (haxe_rust-j7q4), and their output here must not change.

	Not here: a constant-name `Type.resolveClass` lives in this fixture, but a computed name (which
	rejects every class of the program) has its own fixture, `inferred_value_struct_reflection_name`.
**/
class IdentityPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class SearchPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class NullPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class PlainPoint {
	public final x:Int;
	public final y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}
}

class DynamicPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class NamedPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class ResolvedPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class BasePoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function describe():String {
		return "base " + x;
	}
}

class ChildPoint extends BasePoint {
	public function new(x:Int) {
		super(x);
	}

	override public function describe():String {
		return "child " + x;
	}
}

interface HasX {
	function getX():Int;
}

class InterfacePoint implements HasX {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function getX():Int {
		return x;
	}
}

class MutablePoint {
	public var x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class MapPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class GenericPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class CapturedPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class ThrownPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class PayloadPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class TestedPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class AnonymousPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

/** Compared by identity, so it stays a class; `Holder` contains it and must stay a class too. **/
class Inner {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class Holder {
	public final inner:Inner;
	public final weight:Int;

	public function new(inner:Inner, weight:Int) {
		this.inner = inner;
		this.weight = weight;
	}
}

/** Written past the end of a local array: Haxe fills the gap with `null`. **/
class GapPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

/** Written past the end of an array held in a field. **/
class FieldGapPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class FieldGapHolder {
	public var items:Array<FieldGapPoint>;

	public function new() {
		items = [new FieldGapPoint(1)];
	}
}

/** Written into an empty array. **/
class EmptyGapPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

/** Overwritten by index inside the array (no read of the old element first). **/
class OverwritePoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

/** A read-modify-write is guarded only while no array of the class shrinks; this one is popped. **/
class ShrinkPoint {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function bump():ShrinkPoint {
		return new ShrinkPoint(x + 1);
	}
}

enum Marker {
	At(p:PayloadPoint);
}

enum Mood {
	Calm;
	Angry(level:Int);
}

enum abstract Channel(String) to String {
	var Email = "email";
	var Sms = "sms";
}

enum Note {
	Empty;
	Text(body:String);
}

/** An enum field (a Clone struct candidate) compared by identity. **/
class MoodIdentity {
	public final mood:Mood;
	public final weight:Int;

	public function new(mood:Mood, weight:Int) {
		this.mood = mood;
		this.weight = weight;
	}
}

/** Holds a class that stays shared, so it stays shared too. **/
class MoodHolder {
	public final inner:MoodIdentity;
	public final mood:Mood;

	public function new(inner:MoodIdentity, mood:Mood) {
		this.inner = inner;
		this.mood = mood;
	}
}

/** Assigned `null`. **/
class MoodNull {
	public final mood:Mood;

	public function new(mood:Mood) {
		this.mood = mood;
	}
}

/** Stored as Dynamic. **/
class MoodDynamic {
	public final mood:Mood;

	public function new(mood:Mood) {
		this.mood = mood;
	}
}

/** Named by reflection. **/
class MoodReflect {
	public final mood:Mood;

	public function new(mood:Mood) {
		this.mood = mood;
	}
}

/** Written past the end of a local array. **/
class MoodGap {
	public final mood:Mood;

	public function new(mood:Mood) {
		this.mood = mood;
	}
}

/** Stored as a `Map` value. **/
class MoodMap {
	public final mood:Mood;

	public function new(mood:Mood) {
		this.mood = mood;
	}
}

/**
	Classes that hold a String: shared in metal (a metal String copy allocates), Clone structs in portable
	(haxe_rust-j7q4). Each is used in ways that inference accepts.
**/
class Contact {
	public final name:String;
	public final email:String;

	public function new(name:String, email:String) {
		this.name = name;
		this.email = email;
	}

	public function display():String {
		return name + " <" + email + ">";
	}

	public function withName(newName:String):Contact {
		return new Contact(newName, email);
	}

	public function toString():String {
		return "Contact(" + name + ")";
	}
}

/** An enum abstract over String. **/
class ChannelOnly {
	public final channel:Channel;
	public final count:Int;

	public function new(channel:Channel, count:Int) {
		this.channel = channel;
		this.count = count;
	}
}

/** An enum with a String payload. **/
class Annotated {
	public final note:Note;
	public final id:Int;

	public function new(note:Note, id:Int) {
		this.note = note;
		this.id = id;
	}

	public function text():String {
		return switch (note) {
			case Empty: "-";
			case Text(body): body;
		}
	}
}

/** Holds a String-holding class. **/
class ContactHolder {
	public final contact:Contact;
	public final priority:Int;

	public function new(contact:Contact, priority:Int) {
		this.contact = contact;
		this.priority = priority;
	}
}

class Main {
	static function count<T>(items:Array<T>):Int {
		return items.length;
	}

	static function same(a:Dynamic, b:Dynamic):Bool { // dynamic-usage-guard: allow fixture: a Dynamic round trip must keep the class a shared reference
		return a == b;
	}

	static function moodName(m:Mood):String {
		return switch (m) {
			case Calm: "calm";
			case Angry(level): "angry " + level;
		}
	}

	static function readPoint(record:{point:AnonymousPoint}):Int {
		return record.point.x;
	}

	static function main() {
		var identity = new IdentityPoint(1);
		var alias = identity;
		Sys.println("identity alias: " + (identity == alias));
		Sys.println("identity copy: " + (identity == new IdentityPoint(1)));

		var s1 = new SearchPoint(1);
		var s2 = new SearchPoint(1);
		var searched = [s1, s2];
		Sys.println("indexOf: " + searched.indexOf(s2) + " " + searched.indexOf(new SearchPoint(1)));

		var maybe:NullPoint = null;
		Sys.println("null: " + (maybe == null));
		maybe = new NullPoint(3);
		Sys.println("not null: " + (maybe != null) + " " + maybe.x);

		var plain = new PlainPoint(4, 5);
		Sys.println("plain fields: " + plain.x + " " + plain.y);
		Sys.println("plain string: " + (Std.string(plain).length > 0));

		var dyn:Dynamic = new DynamicPoint(6); // dynamic-usage-guard: allow fixture: a Dynamic round trip must keep the class a shared reference
		var back:DynamicPoint = dyn;
		Sys.println("dynamic: " + back.x + " " + same(dyn, back));

		var named = new NamedPoint(7);
		Sys.println("class name: " + Type.getClassName(NamedPoint) + " " + named.x);

		var resolved = new ResolvedPoint(8);
		Sys.println("resolved: " + (Type.resolveClass("ResolvedPoint") != null) + " " + resolved.x);

		var poly:BasePoint = new ChildPoint(9);
		Sys.println(poly.describe() + " / " + new BasePoint(10).describe());

		var face:HasX = new InterfacePoint(11);
		Sys.println("interface: " + face.getX());

		var m1 = new MutablePoint(12);
		var m2 = m1;
		m2.x = 13;
		Sys.println("mutable alias: " + m1.x);

		var byName = new Map<String, MapPoint>();
		byName.set("a", new MapPoint(14));
		Sys.println("map: " + byName.get("a").x);

		var generic = [new GenericPoint(15), new GenericPoint(16)];
		Sys.println("generic: " + count(generic) + " " + generic[0].x);

		var captured = new CapturedPoint(17);
		var read = () -> captured.x;
		captured = new CapturedPoint(18);
		Sys.println("captured: " + read());

		try {
			throw new ThrownPoint(19);
		} catch (e:ThrownPoint) {
			Sys.println("caught: " + e.x);
		}

		switch (At(new PayloadPoint(20))) {
			case At(p):
				Sys.println("payload: " + p.x);
		}

		var tested = new TestedPoint(21);
		Sys.println("isOfType: " + Std.isOfType(tested, TestedPoint) + " " + tested.x);

		var record = {point: new AnonymousPoint(22)};
		Sys.println("anonymous: " + readPoint(record));

		var holder = new Holder(new Inner(23), 2);
		var innerAlias = holder.inner;
		Sys.println("holder: " + (innerAlias == holder.inner) + " " + holder.inner.x * holder.weight);

		var gaps = [new GapPoint(1)];
		gaps[3] = new GapPoint(4);
		Sys.println("gap: " + gaps.length + " " + gaps[3].x);

		var fieldGaps = new FieldGapHolder();
		fieldGaps.items[2] = new FieldGapPoint(3);
		Sys.println("field gap: " + fieldGaps.items.length + " " + fieldGaps.items[2].x);

		var empty = [];
		empty[2] = new EmptyGapPoint(5);
		Sys.println("empty gap: " + empty.length + " " + empty[2].x);

		var overwritten = [new OverwritePoint(1), new OverwritePoint(2)];
		var kept = overwritten.copy();
		overwritten[0] = new OverwritePoint(-1);
		Sys.println("overwrite: " + overwritten[0].x + " " + kept[0].x);

		var shrinking = [new ShrinkPoint(1), new ShrinkPoint(2)];
		shrinking[0] = shrinking[0].bump();
		shrinking.pop();
		Sys.println("shrink: " + shrinking.length + " " + shrinking[0].x);

		var mood = new MoodIdentity(Calm, 1);
		var moodAlias = mood;
		Sys.println("mood identity: " + (mood == moodAlias) + " " + (mood == new MoodIdentity(Calm, 1)) + " " + mood.weight);
		var moodHolder = new MoodHolder(mood, Angry(2));
		Sys.println("mood holder: " + moodHolder.inner.weight + " " + moodName(moodHolder.mood));

		var moodNull:MoodNull = null;
		Sys.println("mood null: " + (moodNull == null));
		moodNull = new MoodNull(Angry(3));
		Sys.println("mood not null: " + moodName(moodNull.mood));

		var moodDyn:Dynamic = new MoodDynamic(Angry(4)); // dynamic-usage-guard: allow fixture: a Dynamic round trip must keep the class a shared reference
		var moodBack:MoodDynamic = moodDyn;
		Sys.println("mood dynamic: " + same(moodDyn, moodBack) + " " + switch (moodBack.mood) {
			case Calm: "calm";
			case Angry(level): "angry " + level;
		});

		var reflected = new MoodReflect(Calm);
		Sys.println("mood reflect: " + Type.getClassName(MoodReflect) + " " + moodName(reflected.mood));

		var gaps = [new MoodGap(Calm)];
		gaps[2] = new MoodGap(Angry(5));
		Sys.println("mood gap: " + gaps.length + " " + moodName(gaps[2].mood));

		var moods = new Map<Int, MoodMap>();
		moods.set(1, new MoodMap(Angry(6)));
		Sys.println("mood map: " + moodName(moods.get(1).mood));

		var ada = new Contact("Ada", "ada@example.com");
		var contacts = [ada, new Contact("Bob", "bob@example.com")];
		var renamed = contacts.map(c -> c.withName(c.name + "!"));
		Sys.println("contact: " + ada.display() + " " + renamed[1].name + " " + contacts[0] + " " + Std.string(renamed[0]));
		var channels = [new ChannelOnly(Email, 1), new ChannelOnly(Sms, 2)];
		Sys.println("channel: " + channels[1].channel + " " + (channels[0].channel == Email) + " " + channels[0].count);
		var notes = [new Annotated(Text("hello"), 1), new Annotated(Empty, 2)];
		for (n in notes)
			Sys.println("annotated: " + n.id + " " + n.text());
		var holder = new ContactHolder(ada, 3);
		Sys.println("contact holder: " + holder.contact.display() + " " + holder.priority);
	}
}
