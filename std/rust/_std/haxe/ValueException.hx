package haxe;

/**
	The exception that `catch (e:haxe.Exception)` and `catch (e:haxe.ValueException)` give for a thrown value
	that is not an exception: `throw "text"`, `throw 12`.

	Why
	- A program can ask for the thrown value itself: `Std.downcast(e, ValueException).value`.

	What
	- Haxe's own class, plus the function that generated catch code calls.

	How
	- A program that never names this class does not contain it. Its catches use `haxe.Exception.caught`, so
	  `haxe.Exception` has no subclass there and stays a plain struct (haxe_rust-whq5).
**/
@:coreApi
class ValueException extends Exception {
	public var value(default, null):Any;

	/** Wraps a thrown value that is not an exception. Generated catch code calls it when the program names this class. **/
	@:ifFeature("haxe.ValueException.*")
	static private function caught(value:Any):ValueException {
		return new ValueException(value, null, value);
	}

	/** `caught` for `catch (e:haxe.Exception)`. **/
	@:ifFeature("haxe.ValueException.*")
	static private function caughtAsException(value:Any):Exception {
		return new ValueException(value, null, value);
	}

	public function new(value:Any, ?previous:Exception, ?native:Any):Void {
		super(Std.string(value), previous, native);
		this.value = value;
	}

	override private function unwrap():Any {
		return value;
	}
}
