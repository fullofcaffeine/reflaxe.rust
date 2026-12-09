package incr;

/** With `-D rust_nested_modules`, a later step adds a class in `incr.tree`, a child module of this one. **/
class Tree {
	public static function size():Int {
		return 1;
	}
}
