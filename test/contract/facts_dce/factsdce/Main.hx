package factsdce;

/**
	Fixture of `test/scripts/facts-read-log.test.js` compiled with `-dce full`: another module (`Other`)
	decides which members of `Probed` and `Inner` survive, and the Rust of `Asker` and `Holder` depends on
	those member lists without either being typed again. Variant defines drop one use each.
**/
class Main {
	static function main():Void {
		var probed = new Probed();
		var inner = new Inner();
		trace(Asker.has(probed));
		Other.go(probed, inner);
		trace(new Holder(inner).inner.id);
	}
}
