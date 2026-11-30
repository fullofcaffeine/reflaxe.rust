class Main {
	static var conditionCalls = 0;
	static var workCalls = 0;

	static function condition(result:Bool):Bool {
		conditionCalls++;
		return result;
	}

	static function work():Void {
		workCalls++;
	}

	static function main():Void {
		var x = if (1 < 2) 10 else 20;
		trace(x);

		if (condition(true)) {
		} else {
			work();
		}
		if (condition(false)) {
		} else {
			work();
		}

		switch 1 {
			case count if (count == 0):
			case _: work();
		}

		trace('$conditionCalls:$workCalls');
	}
}
