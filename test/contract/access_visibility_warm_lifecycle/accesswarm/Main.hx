package accesswarm;

#if access_probe
@:access(accesswarm.Target)
#end
class Main {
	static function main():Void {
		#if access_probe
		Sys.println(new Target().hidden() == 7 && localOnly());
		final child = new accesswarm.Target.Child();
		Sys.println(child.inheritedValue() == 11 && child.replacedValue() == 17);
		#else
		final target = new Target();
		Sys.println(target != null && localOnly());
		#end
	}

	static function localOnly():Bool {
		return true;
	}
}
