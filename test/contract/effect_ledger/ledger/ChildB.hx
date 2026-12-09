package ledger;

class ChildB extends Base {
	public function new() {
		super();
	}

	public function more(v:Int):Void {
		put(v);
		d = "text";
	}
}
