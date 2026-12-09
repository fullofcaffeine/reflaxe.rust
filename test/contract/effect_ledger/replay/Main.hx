/**
	Program of `test/scripts/effect-ledger.test.js` with a span that saves two Dynamic actions and is
	replayed by subclasses: `Boxes.two` puts both boxes at one source position inside `Base`'s
	constructor and method, which `ChildA` and `ChildB` emit again. Every action must count as consumed
	once, with the other emissions as replays.
**/
class Main {
	static function main() {
		new Base().show(true);
		new ChildA().show(true);
		new ChildB().show(false);
	}
}
