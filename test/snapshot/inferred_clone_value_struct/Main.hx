/**
	Generated-shape contract for inferred Clone value structs (haxe_rust-weqr).

	`Task` holds a plain enum with Int payloads, an enum abstract over Int, and an Int; `Assignment` holds
	a `Task` and an enum abstract over Float. No use can tell a copy from a shared reference, so both lower
	to `#[derive(Clone, Debug)]` structs (Haxe enums are not `Copy`) with `&self` methods and no `HxRef`.
	`Badge` holds only an Int and an enum abstract over Int, so it stays a `Copy` struct. `Contact` holds a
	String, so it stays a shared class: a String clone allocates (see `value_struct_inference.txt`).

	Reuse sites: a value read again later is cloned (`a.clone()`), and its last use moves it; an enum field
	of a struct place is cloned where it is stored; a method borrows its receiver (`Task::describe(&a)`);
	a struct field of an ordinary class is cloned out of the cell.
**/
enum abstract Level(Int) to Int {
	var Basic = 1;
	var Gold = 2;
}

enum abstract Weight(Float) to Float {
	var Light = 0.5;
	var Heavy = 2.5;
}

enum Status {
	Open;
	Blocked(code:Int);
}

class Task {
	public final id:Int;
	public final status:Status;
	public final level:Level;

	public function new(id:Int, status:Status, level:Level) {
		this.id = id;
		this.status = status;
		this.level = level;
	}

	public function describe():String {
		var state = switch (status) {
			case Open: "open";
			case Blocked(code): "blocked " + code;
		}
		return "#" + id + " " + state;
	}

	public function withStatus(next:Status):Task {
		return new Task(id, next, level);
	}

	public function same():Task {
		return this;
	}
}

class Assignment {
	public final task:Task;
	public final weight:Weight;

	public function new(task:Task, weight:Weight) {
		this.task = task;
		this.weight = weight;
	}

	public function summary():String {
		return task.describe() + " w=" + weight;
	}

	public function status():Status {
		return task.status;
	}
}

class Badge {
	public final level:Level;
	public final count:Int;

	public function new(level:Level, count:Int) {
		this.level = level;
		this.count = count;
	}
}

class Contact {
	public final name:String;

	public function new(name:String) {
		this.name = name;
	}
}

class Board {
	public var latest:Task;

	public function new(first:Task) {
		this.latest = first;
	}
}

class Main {
	static function label(t:Task):String {
		return "T" + t.id;
	}

	static function main() {
		var a = new Task(1, Open, Basic);
		var b = new Task(2, Blocked(7), Gold);
		Sys.println(label(a));
		Sys.println(a.describe() + " / " + a.same().id);
		var tasks = [a, b];
		var blocked = tasks.map(t -> t.withStatus(Blocked(t.id)));
		Sys.println(blocked[0].describe() + " " + blocked.length);
		var assignment = new Assignment(a, Heavy);
		Sys.println(assignment.summary() + " " + assignment.task.id);
		Sys.println(switch (assignment.status()) {
			case Open: "open";
			case Blocked(code): "code " + code;
		});
		var badge = new Badge(Basic, 3);
		var badgeCopy = badge;
		Sys.println(badgeCopy.count + badge.level);
		var board = new Board(b);
		Sys.println(board.latest.describe());
		var contact = new Contact("Ada");
		Sys.println(contact.name);
	}
}
