import accesscase.ImportedTarget;
import accesscase.InheritedChild;
import accesscase.InheritedSibling;

@:access(EnumProbe)
@:access(accesscase.ImportedTarget)
@:access(accesscase.InheritedChild)
class Main {
	static function main():Void {
		final child = new InheritedChild();
		final hiddenMethod = child.hidden;
		final sibling = new InheritedSibling();
		Sys.println(new EnumProbe().check()
			&& new ImportedTarget().secret() == 7
			&& child.hidden() == 11
			&& hiddenMethod() == 11
			&& sibling != null
			&& localOnly());
	}

	static function localOnly():Bool {
		return true;
	}
}
