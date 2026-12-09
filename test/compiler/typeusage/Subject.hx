package typeusage;

import typeusage.Kinds.Base;
import typeusage.Kinds.Color;
import typeusage.Kinds.Meters;
import typeusage.Kinds.Mode;
import typeusage.Kinds.Named;
import typeusage.Kinds.Pair as Couple;
import typeusage.Kinds.twice;

private class Local {
	public function new() {}
}

private typedef LocalCode = Int;

/**
	The class whose type usage TypeUsageTrackerContract prints. `otherPair` has the alias typedef of
	`typeusage.sub.Other`, which prints the same path as this module's `Couple`; `subBase` names a class
	with the same module and class names as `Base` in another package.
**/
class Subject extends Base implements Named {
	public var color:Color = Red;
	public var pair:Couple = {left: 1, right: "a"};
	public var distance:Meters = 2.0;
	public var callback:Null<(Int) -> String> = null;
	public var code:LocalCode = 3;
	public var mode:Mode = On;
	public var otherPair = typeusage.sub.Other.make();
	public var subBase:Null<typeusage.sub.Kinds.Base> = null;

	public function new() {
		super();
	}

	public function name():String {
		var local = new Local();
		return Std.string(local) + Kinds.helper() + twice(1);
	}

	public static function make():Subject
		return new Subject();
}
