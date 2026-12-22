// How a null field is stored depends on the type argument, which generic code does not know.
class Main {
	static function record<T>(value:Null<T>):{value:Null<T>} {
		return {value: value};
	}

	static function main():Void {
		record(1);
	}
}
