package reuse;

import rust.process.CurrentProcess;

class Main {
	static function main():Void {
		if (Helper.half(SampleApi.answer() * 2) != 42)
			CurrentProcess.exit(1);
	}
}
