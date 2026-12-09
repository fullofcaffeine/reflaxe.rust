package incr;

/**
	Typed by the initialization macro `EarlyTyper` in the last check of the test, before the compiler's
	build hook exists. Only `Int`: before the compiler's own initialization macro adds its standard-library
	overrides, a class that names `String` would be typed against the wrong `String`.
**/
class Early {
	public static function value():Int {
		return 1;
	}
}
