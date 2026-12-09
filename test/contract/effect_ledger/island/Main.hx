import Fast.FastMode;
import Fast.FastToken;

/**
	Portable program of `test/scripts/effect-ledger.test.js` with one metal island (`Fast.hx`).
	`Main` is not in the island, so its `metal-island` answer is `0`.
**/
class Main {
	static function main() {
		var token = One;
		var mode = On;
		var tokenValue = switch (token) {
			case Zero: 0;
			case One: 1;
		};
		var modeValue = switch (mode) {
			case On: 10;
			case Off: 20;
		};
		trace(tokenValue + modeValue);
	}
}
