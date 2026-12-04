package aliases;

class Labels {}

class Tag {
	public final text:String;

	public function new(text:String) {
		this.text = text;
	}
}

/** Prints `aliases._Labels.Name`, like `Main`'s `import aliases.Labels.Tag as Name`. **/
private typedef Name = String;

class Directory {
	public static function describe(name:Name):Name {
		var described:Name = "name:" + name;
		return described;
	}
}
