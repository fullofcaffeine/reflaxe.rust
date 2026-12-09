package factsdce;

/** Derives `Debug` only when every field's class can, so it depends on `Inner`'s member list. **/
class Holder {
	public var inner:Inner;

	public function new(inner:Inner) {
		this.inner = inner;
	}
}
