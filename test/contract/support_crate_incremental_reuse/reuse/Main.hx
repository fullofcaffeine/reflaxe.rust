package reuse;

import rust.process.CurrentProcess;

class Main {
	static function main():Void {
		if (SampleApi.answer() != 42)
			CurrentProcess.exit(1);
	}
}
