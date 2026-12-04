/**
	Contract for inferred Clone value structs (haxe_rust-weqr): an ordinary class without `@:rustStruct`
	whose `final` fields hold plain enums, enum abstracts over Int/Float/Bool, scalars, or other inferred
	classes lowers to a plain Rust `Clone` struct (not `Copy`, because Haxe enums are not `Copy`) when no use
	can tell a copy from a shared reference. Output must stay equal to the Haxe interpreter.

	Classes that hold a String are covered by `inferred_string_value_struct` (portable structs) and
	`inferred_value_struct_rejected` (shared in metal).

	- `Task`: a plain enum with Int and enum-abstract payloads, an enum abstract over Int, and an Int;
	  methods that read fields, build new values, and return `this`.
	- `Assignment`: a nested Clone struct, an enum abstract over Float, a Bool enum abstract, and a plain
	  enum without payloads.
	- `Badge`: only an Int and an enum abstract over Int, so it stays a `Copy` struct.
	- Values pushed to arrays, read by index, iterated, mapped and filtered with closures, copied, passed to
	  and returned from functions, held by an ordinary class whose field is replaced, captured by closures,
	  bound as method values, stored in a static final, and reassigned in locals.
	- Closures inside methods that read a field of `this`, call a method on `this`, and return `this`.
	- A local array that stays a plain `Vec`, read by index, iterated, and updated in place.
	- `toString` directly, through concatenation, and through `Std.string`, and a `switch` over an enum field.
**/
enum abstract Level(Int) to Int {
	var Basic = 1;
	var Gold = 2;
}

enum abstract Weight(Float) to Float {
	var Light = 0.5;
	var Heavy = 2.5;
}

enum abstract Urgent(Bool) to Bool {
	var Yes = true;
	var No = false;
}

enum Status {
	Open;
	Blocked(code:Int);
	Scored(points:Int, level:Level);
}

enum Lane {
	Left;
	Right;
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
			case Scored(points, level): "scored " + points + "@" + level;
		}
		return "#" + id + " " + state;
	}

	public function withStatus(next:Status):Task {
		return new Task(id, next, level);
	}

	public function promote():Task {
		return new Task(id + 100, status, Gold);
	}

	public function same():Task {
		return this;
	}

	public function isBlocked():Bool {
		return switch (status) {
			case Blocked(_): true;
			case _: false;
		}
	}

	public function labels(prefixes:Array<String>):Array<String> {
		return prefixes.map(p -> p + id);
	}

	public function variants(ids:Array<Int>):Array<Task> {
		return ids.map(i -> withStatus(Blocked(i)));
	}

	public function teller():() -> String {
		return () -> "task " + id;
	}

	public function keeper():() -> Task {
		return () -> this;
	}

	public function toString():String {
		return "Task(" + describe() + ")";
	}
}

class Assignment {
	public final task:Task;
	public final weight:Weight;
	public final urgent:Urgent;
	public final lane:Lane;

	public function new(task:Task, weight:Weight, urgent:Urgent, lane:Lane) {
		this.task = task;
		this.weight = weight;
		this.urgent = urgent;
		this.lane = lane;
	}

	public function summary():String {
		return task.describe() + " w=" + weight + (urgent ? " urgent" : "") + " " + (lane == Left ? "L" : "R");
	}

	public function taskId():Int {
		return task.id;
	}

	public function retask(next:Status):Assignment {
		return new Assignment(task.withStatus(next), weight, urgent, lane);
	}

	public function toString():String {
		return "Assignment(" + task + ")";
	}
}

class Badge {
	public final level:Level;
	public final count:Int;

	public function new(level:Level, count:Int) {
		this.level = level;
		this.count = count;
	}

	public function toString():String {
		return "Badge(" + level + " x" + count + ")";
	}
}

/** An ordinary class (mutable field) that stores a Clone struct and replaces it. **/
class Board {
	public var latest:Task;
	public var history:Array<Task>;

	public function new(first:Task) {
		this.latest = first;
		this.history = [first];
	}

	public function receive(t:Task):Void {
		latest = t;
		history.push(t);
	}
}

class Main {
	static final IDLE = new Task(0, Open, Basic);

	static function ids(tasks:Array<Task>):String {
		var out = [];
		for (t in tasks)
			out.push(t.id);
		return out.join(",");
	}

	static function highest(tasks:Array<Task>):Task {
		var best = tasks[0];
		for (t in tasks)
			if (t.id > best.id)
				best = t;
		return best;
	}

	static function name(t:Task):String {
		return "T" + t.id;
	}

	static function echo(t:Task):Task {
		return t;
	}

	static function main() {
		var a = new Task(1, Open, Basic);
		var b = new Task(2, Blocked(7), Gold);
		var alias = a;
		Sys.println(a.describe());
		Sys.println(alias.describe());
		Sys.println(name(a) + " " + name(a));
		Sys.println(echo(b).toString());
		Sys.println("task " + a);
		Sys.println(Std.string(b));
		Sys.println(a.isBlocked() + " " + b.isBlocked());
		Sys.println(a.same().id + " " + a.level);
		Sys.println(a.labels(["x", "y"]).join(","));
		Sys.println(ids(a.variants([5, 6])) + " " + a.id);
		var tell = a.teller();
		Sys.println(tell() + " " + tell());
		var keep = b.keeper();
		Sys.println(keep().describe() + " " + keep().id);

		var local = [new Task(10, Open, Basic), new Task(11, Scored(3, Gold), Gold)];
		for (t in local)
			Sys.println(t.describe());
		Sys.println(local[0].id + " " + local[1].describe());
		local[0] = local[0].withStatus(Blocked(1));
		Sys.println(local[0].describe() + " " + local.length);
		var picked = a.id > 5 ? a : b;
		Sys.println(picked.id + " " + a.id + " " + b.id);

		var current = a;
		current = current.promote();
		current = current.withStatus(Scored(current.id, current.level));
		Sys.println(current.describe() + " / " + a.describe());

		var tasks = [a, b];
		tasks.push(IDLE);
		tasks.push(new Task(3, Scored(9, Basic), Basic));
		Sys.println(ids(tasks));
		Sys.println(tasks[1].describe() + " " + tasks.length);
		var promoted = tasks.map(t -> t.promote());
		Sys.println(ids(promoted));
		var copied = tasks.copy();
		copied.push(new Task(4, Open, Gold));
		Sys.println(tasks.length + " " + copied.length + " " + copied[4].id);
		var blocked = tasks.filter(t -> t.isBlocked());
		Sys.println(ids(blocked));
		for (i in 0...tasks.length)
			tasks[i] = tasks[i].withStatus(Blocked(i));
		Sys.println(ids(tasks) + " " + tasks[3].describe() + " / " + copied[3].describe());
		Sys.println(highest(copied).id);

		var assignments = [
			new Assignment(a, Light, No, Left),
			new Assignment(b, Heavy, Yes, Right),
			new Assignment(IDLE, Light, Yes, Right)
		];
		for (x in assignments)
			Sys.println(x.summary());
		var moved = assignments[1].retask(Open);
		Sys.println(moved.summary() + " / " + assignments[1].summary());
		Sys.println(moved.taskId() + " " + assignments[0].task.id + " " + assignments[2].task.describe());
		var inner = assignments[1].task;
		Sys.println(inner.describe() + " " + assignments[1].weight);
		Sys.println("assignment " + assignments[0]);
		switch (assignments[1].task.status) {
			case Blocked(code):
				Sys.println("code " + code);
			case _:
				Sys.println("not blocked");
		}

		var badges = [new Badge(Basic, 1), new Badge(Gold, 3)];
		var badgeCopy = badges[1];
		Sys.println(badgeCopy + " " + badges[0]);

		var board = new Board(a);
		board.receive(b);
		board.receive(current);
		Sys.println(board.latest.describe() + " " + board.history.length + " " + ids(board.history));

		var show = () -> "seen " + b.id;
		Sys.println(show());
		Sys.println(show());
		Sys.println(b.describe());

		var describeB = b.describe;
		Sys.println(describeB());
		Sys.println(tasks.map(name)[0]);
	}
}
