class Button {
	final name:String;

	public function new(name:String)
		this.name = name;

	public dynamic function onClick():String
		return name + " clicked";
}

/** An object with a dynamic function is freed when nothing uses it any more (haxe_rust-fxol). **/
class Main {
	static function use():Void {
		var plain = new Button("plain");
		Lifetime.watch(plain);
		Sys.println(plain.onClick());

		var changed = new Button("changed");
		Lifetime.watch(changed);
		changed.onClick = () -> "other";
		Sys.println(changed.onClick());

		var read = new Button("read");
		Lifetime.watch(read);
		var handler = read.onClick;
		Sys.println(handler());
		Sys.println(Lifetime.alive());
	}

	static function main() {
		use();
		Sys.println(Lifetime.alive());
	}
}
