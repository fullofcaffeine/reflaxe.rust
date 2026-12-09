/**
	Contract for portable inferred value structs that hold Strings (haxe_rust-j7q4): a portable String is
	shared immutable text, so an immutable class with `String` fields, an enum abstract over String, or an
	enum with a String payload lowers to a plain Rust `Clone` struct when no use can tell a copy from a
	shared reference. Output must stay equal to the Haxe interpreter. (Metal keeps such classes shared.)

	- `Contact`: two Strings (one may be null), an Int, and an enum abstract over String.
	- `Note`: an enum with a String payload and a nested `Contact`.
	- Values in arrays, read by index, iterated, sorted, mapped and filtered with closures, passed to
	  functions, returned, reused after being passed, rebuilt from old values, compared by field, and
	  converted with their own `toString`.
**/
enum abstract Channel(String) to String {
	var Mail = "mail";
	var Phone = "phone";
}

enum Body {
	Text(text:String);
	Ping(count:Int);
	Empty;
}

class Contact {
	public final name:String;
	public final email:Null<String>;
	public final age:Int;
	public final channel:Channel;

	public function new(name:String, email:Null<String>, age:Int, channel:Channel) {
		this.name = name;
		this.email = email;
		this.age = age;
		this.channel = channel;
	}

	public function older(years:Int):Contact {
		return new Contact(name, email, age + years, channel);
	}

	public function withName(next:String):Contact {
		return new Contact(next, email, age, channel);
	}

	public function label():String {
		return name + " <" + (email == null ? "none" : email) + "> " + channel;
	}

	public function toString():String {
		return "Contact(" + label() + ", " + age + ")";
	}
}

class Note {
	public final author:Contact;
	public final body:Body;

	public function new(author:Contact, body:Body) {
		this.author = author;
		this.body = body;
	}

	public function text():String {
		return switch (body) {
			case Text(t): author.name + ": " + t;
			case Ping(n): author.name + " pinged " + n;
			case Empty: author.name + " said nothing";
		};
	}

	public function toString():String {
		return "Note(" + text() + ")";
	}
}

class Main {
	static function describe(c:Contact):String {
		return c.name.toUpperCase() + "/" + c.name.length + "/" + c.channel;
	}

	static function youngest(list:Array<Contact>):Contact {
		var best = list[0];
		for (c in list)
			if (c.age < best.age)
				best = c;
		return best;
	}

	static function main() {
		var ana = new Contact("Ana", "ana@example.com", 31, Mail);
		var bo = new Contact("Bo", null, 25, Phone);
		var cy = new Contact("Çy ✓", "", 40, Mail);
		var people = [ana, bo, cy];
		people.push(ana.older(1));
		Sys.println(describe(ana) + " " + describe(ana));
		Sys.println(ana.label() + " | " + bo.label() + " | " + cy.label());
		Sys.println(Std.string(people[1]) + " " + people[3]);
		Sys.println("youngest " + youngest(people).name);

		var renamed = people.map(c -> c.withName(c.name + "!"));
		var mail = people.filter(c -> c.channel == Mail);
		Sys.println([for (c in renamed) c.name].join(",") + " mail=" + mail.length);

		var sorted = people.copy();
		sorted.sort((a, b) -> a.name < b.name ? -1 : (a.name > b.name ? 1 : a.age - b.age));
		Sys.println([for (c in sorted) c.name + ":" + c.age].join(" "));

		var same = 0;
		for (i in 0...people.length)
			for (j in 0...people.length)
				if (people[i].name == people[j].name && people[i].email == people[j].email)
					same++;
		Sys.println("same " + same);

		var notes = [
			new Note(ana, Text("hello")),
			new Note(bo, Ping(3)),
			new Note(cy.older(2), Empty),
			new Note(ana.withName("Ana B"), Text(""))
		];
		var lines = [];
		for (n in notes)
			lines.push(n.text());
		Sys.println(lines.join(" / "));
		Sys.println(notes[2].author.toString() + " " + notes[0]);

		var current = ana;
		for (i in 0...3)
			current = current.older(i).withName(current.name + i);
		Sys.println(current + " " + ana);

		var total = 0;
		var nullEmails = 0;
		for (c in people) {
			total += c.name.length + c.age;
			if (c.email == null)
				nullEmails++;
		}
		Sys.println("total " + total + " null " + nullEmails);
	}
}
