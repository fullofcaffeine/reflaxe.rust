class Main {
	static function main():Void {
		var count = 1;
		var increment = () -> count++;
		increment();
		trace(count);
	}
}
