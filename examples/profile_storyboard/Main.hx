/**
	Profile storyboard demo entrypoint.

	Runs the same scripted board scenario across both profile variants and prints deterministic output.
**/
class Main {
	static function main() {
		Sys.println(Harness.scenarioOutput());
	}
}
