package factsdce;

/** A constant `Reflect.hasField` is lowered to `true` or `false` from `Probed`'s member list. **/
class Asker {
	public static function has(probed:Probed):Bool {
		return Reflect.hasField(probed, "extra");
	}
}
