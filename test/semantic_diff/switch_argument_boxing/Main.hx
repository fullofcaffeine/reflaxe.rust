/**
	A `switch` expression passed straight to a Dynamic parameter (haxe_rust-qx3z). Haxe types the switch
	with the parameter's Dynamic type, and an arm that binds enum arguments becomes a block whose value
	sits at another source position. Lowering converts each arm's value, so each needs its own saved
	boxing decision; the last arm's decision used to be missing.
**/
enum Tree {
	Leaf(v:Int);
	Node(left:Int, right:Int);
	Named(label:String, size:Int);
}

class Holder {
	public var tree:Tree;

	public function new(t:Tree) {
		tree = t;
	}
}

class Main {
	static function show(value:Dynamic):Void { // dynamic-usage-guard: allow the contract is a switch passed to a Dynamic parameter
		Sys.println("show " + value);
	}

	static function describe(t:Tree):Void {
		Sys.println(switch (t) {
			case Leaf(v): v;
			case Node(_, _): 0;
			case Named(label, _): label;
		});
	}

	static function main():Void {
		var h = new Holder(Leaf(4));
		Sys.println(switch (h.tree) {
			case Leaf(v): v;
			case Node(_, _): 0;
			case Named(_, _): -1;
		});
		describe(Node(1, 2));
		describe(Named("tag", 3));
		describe(Leaf(9));

		show(switch (h.tree) {
			case Leaf(v) if (v > 10): "big";
			case Leaf(v): v * 2;
			case _: 1.5;
		});

		for (code in [1, 2, 7]) {
			show(switch (code) {
				case 1: "one";
				case 2:
					var doubled = code * 2;
					doubled;
				default: {
					var label = "n" + code;
					label;
				}
			});
		}

		var t = Named("deep", 5);
		Sys.println(switch (t) {
			case Named(label, size):
				if (size > 3) label + size else size;
			case Leaf(v): v;
			case Node(_, _): "node";
		});

		Sys.println(switch (t) {
			case Named(_, size): switch (size) {
					case 5: "five";
					default: size;
				}
			case _: 0;
		});
	}
}
