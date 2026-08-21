import rust.Result;
import rust.Vec;
import rust.process.CurrentProcess;

#if tail_borrow_case
typedef BorrowedRecord = {
	final value:Int;
}

class Holder {
	public var value:Int;

	public function new(value:Int) {
		this.value = value;
	}

}
#end

class Main {
	static function mark(value:Int):Int {
		switch CurrentProcess.writeStdout(Vec.of(["0".code + value])) {
			case Ok(_):
			case Err(_): fail();
		}
		return value;
	}

	static function direct(value:Int):Int {
		final adjusted = value + 1;
		return mark(adjusted);
	}

	static function withEarlyReturn(value:Int):Int {
		if (value < 0)
			return mark(4);
		return mark(value);
	}

	static function voidReturn(value:Int):Void {
		if (value != 0)
			return;
		fail();
	}

#if tail_borrow_case
	static function borrowedField(holder:Holder):Int {
		return holder.value;
	}

	static function nestedBorrowedRecord(record:BorrowedRecord):Int {
		return {
			final offset = 1;
			record.value + offset;
		};
	}
#end

	static function fail():Void {
		CurrentProcess.exit(1);
	}

	static function main():Void {
		if (direct(1) != 2)
			fail();
		if (withEarlyReturn(-1) != 4)
			fail();
		if (withEarlyReturn(3) != 3)
			fail();
#if tail_borrow_case
		if (borrowedField(new Holder(7)) != 7)
			fail();
		if (nestedBorrowedRecord({value: 7}) != 8)
			fail();
#end
		voidReturn(1);
		switch CurrentProcess.writeStdout(Vec.of(["\n".code])) {
			case Ok(_):
			case Err(_): fail();
		}
	}
}
