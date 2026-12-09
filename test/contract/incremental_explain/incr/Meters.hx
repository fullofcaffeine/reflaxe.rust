package incr;

/** An abstract; a step edits a method body, which re-types its implementation class `_Meters.Meters_Impl_`. **/
abstract Meters(Float) {
	public function new(value:Float) {
		this = value;
	}

	public function doubled():Float {
		return this * 2;
	}
}
