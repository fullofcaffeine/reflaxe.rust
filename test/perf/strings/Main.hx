import rust.Vec;
import rust.process.CurrentProcess;
import sys.thread.Deque;
import sys.thread.Thread;

/**
 * Why: A benchmark must not let Rust replace known inputs with a constant result.
 * What: This fixture-local, precisely typed extern exposes Rust's optimization barrier for the
 * workload sizes. It is instrumentation, not part of any kernel.
 * How: The existing module-shaped extern lowering calls std::hint::black_box directly.
 */
@:native("std::hint")
private extern class BenchmarkHint {
	@:native("black_box")
	public static function opaqueInt(value:Int):Int;
}

/**
 * Why: Application data is mostly records of strings. Copying such a record and reading its fields
 * back is where the string representation costs most (haxe_rust-j7q4).
 * What: A plain data class with two String fields.
 * How: Ordinary fields; the program only constructs and reads it.
 */
class Contact {
	public var name:String;
	public var email:String;

	public function new(name:String, email:String) {
		this.name = name;
		this.email = email;
	}
}

/**
 * Why: Haxe strings are immutable values that programs copy, compare, hash, concatenate, and share
 * across threads. Each case isolates one of those operations so a representation change can be judged
 * per operation (haxe_rust-j7q4): copies should be cheap, and building new text should not regress.
 * What: Ten cases over 2,000 generated words and contacts. Each case returns a checksum; the program
 * writes their combination as four little-endian bytes. With one argument naming a case, only that
 * case runs (for per-case timing); the perf harness runs all cases.
 * How: Sizes cross an optimization barrier before any case runs. The independent oracle in
 * test/scripts/perf-strings-observability.test.js replays the workload in JavaScript and predicts
 * the bytes. Process startup, setup, thread start, and the final write are inside the measured batch.
 */
class Main {
	static inline final WORDS = 2_000;
	static inline final DTO_COPY_ROUNDS = 80;
	static inline final DTO_READ_ROUNDS = 300;
	static inline final COPY_ROUNDS = 240;
	static inline final MAP_ROUNDS = 100;
	static inline final CONCAT_ROUNDS = 120;
	static inline final APPEND_ROUNDS = 160;
	static inline final APPEND_PIECES = 400;
	static inline final SPLIT_ROUNDS = 240;
	static inline final SPLIT_PIECES = 200;
	static inline final THREADS = 4;
	static inline final THREAD_ROUNDS = 80;

	static final CASES = [
		"dto_copy", "dto_read", "copies", "map", "concat", "interp", "append", "buf", "split_join", "threads"
	];

	static function main() {
		var count = BenchmarkHint.opaqueInt(WORDS);
		var words = [for (i in 0...count) "w" + Std.string((i * 7919) % 10007) + (i % 3 == 0 ? "-x" : "")];
		var contacts = [for (i in 0...count) new Contact("name-" + Std.string(i), "user" + Std.string(i) + "@example.com")];
		var args = Sys.args();
		var only = args.length > 0 ? args[0] : null;
		var acc = 0;
		for (name in CASES) {
			if (only == null || only == name) {
				acc = mix(acc, runCase(name, words, contacts));
			}
		}
		switch CurrentProcess.writeStdout(Vec.of([acc & 0xFF, (acc >>> 8) & 0xFF, (acc >>> 16) & 0xFF, (acc >>> 24) & 0xFF])) {
			case Ok(_):
			case Err(_): CurrentProcess.exit(1);
		}
	}

	static inline function mix(acc:Int, value:Int):Int {
		return (acc * 33 + value) & 0xFFFFFF;
	}

	static function runCase(name:String, words:Array<String>, contacts:Array<Contact>):Int {
		return switch name {
			case "dto_copy": dtoCopy(contacts, BenchmarkHint.opaqueInt(DTO_COPY_ROUNDS));
			case "dto_read": dtoRead(contacts, BenchmarkHint.opaqueInt(DTO_READ_ROUNDS));
			case "copies": copies(words, BenchmarkHint.opaqueInt(COPY_ROUNDS));
			case "map": mapCounts(words, BenchmarkHint.opaqueInt(MAP_ROUNDS));
			case "concat": concat(words, BenchmarkHint.opaqueInt(CONCAT_ROUNDS));
			case "interp": interpolate(words, BenchmarkHint.opaqueInt(CONCAT_ROUNDS));
			case "append": append(words, BenchmarkHint.opaqueInt(APPEND_ROUNDS), BenchmarkHint.opaqueInt(APPEND_PIECES));
			case "buf": buffer(words, BenchmarkHint.opaqueInt(APPEND_ROUNDS), BenchmarkHint.opaqueInt(APPEND_PIECES));
			case "split_join": splitJoin(words, BenchmarkHint.opaqueInt(SPLIT_ROUNDS), BenchmarkHint.opaqueInt(SPLIT_PIECES));
			case "threads": threads(words, BenchmarkHint.opaqueInt(THREADS), BenchmarkHint.opaqueInt(THREAD_ROUNDS));
			case _: -1;
		}
	}

	/** Iterate a shared array of records and copy each record into a new array. */
	static function dtoCopy(contacts:Array<Contact>, rounds:Int):Int {
		var acc = 0;
		for (round in 0...rounds) {
			var copies = new Array<Contact>();
			for (contact in contacts) {
				copies.push(new Contact(contact.name, contact.email));
			}
			var sample = copies[round % copies.length];
			acc = mix(acc, copies.length + sample.name.length + sample.email.length + round);
		}
		return acc;
	}

	/** Index a shared array of records and copy both fields into locals. */
	static function dtoRead(contacts:Array<Contact>, rounds:Int):Int {
		var acc = 0;
		for (round in 0...rounds) {
			for (i in 0...contacts.length) {
				var contact = contacts[i];
				var name = contact.name;
				var email = contact.email;
				acc = mix(acc, name.length + email.length + round);
			}
		}
		return acc;
	}

	/** Copy array elements into locals and pass them as arguments; the source stays alive. */
	static function copies(words:Array<String>, rounds:Int):Int {
		var acc = 0;
		for (round in 0...rounds) {
			for (i in 0...words.length) {
				var first = words[i];
				var second = first;
				acc = mix(acc, pairLength(first, second));
				acc = mix(acc, first.length + round);
			}
		}
		return acc;
	}

	static function pairLength(left:String, right:String):Int {
		return left.length + right.length;
	}

	/** Count words in a Map<String, Int>: one get and one set per word. */
	static function mapCounts(words:Array<String>, rounds:Int):Int {
		var counts = new Map<String, Int>();
		for (_ in 0...rounds) {
			for (word in words) {
				var seen = counts.get(word);
				counts.set(word, seen == null ? 1 : seen + 1);
			}
		}
		var acc = 0;
		for (word in words) {
			acc = mix(acc, counts.get(word));
		}
		return acc;
	}

	/** Build new text with `a + b`. */
	static function concat(words:Array<String>, rounds:Int):Int {
		var acc = 0;
		for (_ in 0...rounds) {
			for (i in 0...words.length - 1) {
				var joined = words[i] + "/" + words[i + 1];
				acc = mix(acc, joined.length);
			}
		}
		return acc;
	}

	/** Build new text with string interpolation. */
	static function interpolate(words:Array<String>, rounds:Int):Int {
		var acc = 0;
		for (_ in 0...rounds) {
			for (i in 0...words.length - 1) {
				var left = words[i];
				var right = words[i + 1];
				var label = '$left=$right;';
				acc = mix(acc, label.length);
			}
		}
		return acc;
	}

	/** Grow one string with `+=`. */
	static function append(words:Array<String>, rounds:Int, pieces:Int):Int {
		var acc = 0;
		for (round in 0...rounds) {
			var text = "";
			for (i in 0...pieces) {
				text += words[(i + round) % words.length];
			}
			acc = mix(acc, text.length);
		}
		return acc;
	}

	/** Grow one string with StringBuf. */
	static function buffer(words:Array<String>, rounds:Int, pieces:Int):Int {
		var acc = 0;
		for (round in 0...rounds) {
			var buf = new StringBuf();
			for (i in 0...pieces) {
				buf.add(words[(i + round) % words.length]);
				buf.addChar(44);
			}
			acc = mix(acc, buf.toString().length);
		}
		return acc;
	}

	/** Split a line into fields and join them back. */
	static function splitJoin(words:Array<String>, rounds:Int, pieces:Int):Int {
		var line = words.slice(0, pieces).join(",");
		var acc = 0;
		for (round in 0...rounds) {
			var fields = line.split(",");
			var back = fields.join(";");
			acc = mix(acc, fields.length + back.length + round);
		}
		return acc;
	}

	/** Several threads read the same shared strings. */
	static function threads(words:Array<String>, threadCount:Int, rounds:Int):Int {
		var results = new Deque<Int>();
		for (t in 0...threadCount) {
			Thread.create(() -> {
				var local = 0;
				for (_ in 0...rounds) {
					for (i in 0...words.length) {
						var word = words[(i + t * 7) % words.length];
						local = mix(local, word.length + t);
					}
				}
				results.add(local);
			});
		}
		var sum = 0;
		for (_ in 0...threadCount) {
			sum = (sum + results.pop(true)) & 0xFFFFFF;
		}
		return sum;
	}
}
