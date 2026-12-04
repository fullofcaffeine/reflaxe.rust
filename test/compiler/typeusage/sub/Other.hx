package typeusage.sub;

// The same alias name for the same typedef as `typeusage.Subject` uses; both alias typedefs print
// the target module's path (`typeusage._Kinds.Couple`), so the tracker must still report both.
import typeusage.Kinds.Pair as Couple;

class Other {
	public static function make():Couple
		return {left: 2, right: "b"};
}
