/** Takes a `Dynamic`, so each call boxes its argument. **/
class Sink {
	public static function take(value:Dynamic):Void { // dynamic-usage-guard: allow fixture boxes values at one span on purpose
		trace(value);
	}
}
