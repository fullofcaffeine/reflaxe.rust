/**
	An initialization macro that types `incr.Early` before the compiler's build hook exists. The last check of
	`test/scripts/incremental-explain.test.js` passes it with `--macro` ahead of `-lib reflaxe.rust`; a class
	typed then carries no typing mark, so the incremental cache must not keep it. Nothing else uses it.
**/
class EarlyTyper {
	public static function run():Void {
		haxe.macro.Context.getType("incr.Early");
	}
}
