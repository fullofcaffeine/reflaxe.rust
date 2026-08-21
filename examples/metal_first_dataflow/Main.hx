class Main {
	static function main():Void {
		for (line in Harness.runValid()) {
			Sys.println(line);
		}
		Sys.println(Harness.runInvalid());
	}
}
