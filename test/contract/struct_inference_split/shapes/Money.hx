package shapes;

class Money {
	public final cents:Int;

	public function new(cents:Int) {
		this.cents = cents;
	}

	public function plus(other:Money):Money {
		return new Money(cents + other.cents);
	}
}
