import accesscase.ImportedTarget;

@:access(EnumProbe)
@:access(accesscase.ImportedTarget)
class Main {
	static function main():Void {
		Sys.println(new EnumProbe().check() && new ImportedTarget().secret() == 7 && localOnly());
	}

	static function localOnly():Bool {
		return true;
	}
}
