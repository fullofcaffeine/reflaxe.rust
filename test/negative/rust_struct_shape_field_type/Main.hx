@:rustStruct final class Label {
	public final text:String;

	public function new(text:String) {
		this.text = text;
	}
}

class Main {
	static function main() {
		Sys.println(new Label("a").text);
	}
}
