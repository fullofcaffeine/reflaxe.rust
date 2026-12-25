package factslog;

/**
	Writes `Gauge`'s stored `level` directly (write access `null` allows it in a subclass). Under
	`facts_no_store` it does not, so no emitted code touches the stored value.
**/
class Filler extends Gauge {
	public function fill():Void {
		#if facts_no_store
		trace("nothing stored");
		#else
		level = 3;
		#end
	}

	override public function step(count:Int = #if facts_same_default 1 #else 2 #end):Int {
		return count;
	}
}
