// Operations on an array that an object holds, with arguments that read, change or replace that array.
class Node {
	public var items:Array<Int> = [1, 2, 3];
	public var names:Array<String> = ["a"];
	public var next:Null<Node>;

	public function new() {}

	public function grow():Int {
		items.push(items.length);
		items.push(items[items.length - 1] + items.length);
		return items.length;
	}

	function replace():Int {
		items = [7, 8, 9];
		return 1;
	}

	public function order():Void {
		var old = items;
		items[replace()] = items[2] * 10;
		Sys.println(old.join(",") + " " + items.join(","));
		items.insert(items.length, items.shift());
		items[items[0] - 6] += items.pop();
		items.unshift(items.length);
		items.reverse();
		Sys.println(items.join(","));
	}

	public function text():String {
		names[names.length] = names[0] + names.length;
		names.push(names[names.length - 1] + "!");
		return names.join("/") + names.pop();
	}
}

class Main {
	static function main() {
		var n = new Node();
		Sys.println(n.grow());
		n.order();
		Sys.println(n.text());
		n.next = new Node();
		n.next.next = n;
		n.next.items[n.items.length] = n.next.next.items[0];
		n.next.items.push(n.next.items.length);
		Sys.println(n.next.items.length + " " + n.next.items[n.next.items.length - 1] + " " + n.next.next.next.items.pop());
		var missing:Null<Node> = null;
		try {
			missing.items.push(1);
			Sys.println("no");
		} catch (e:Dynamic) { // dynamic-usage-guard: allow the interpreter and Rust throw different values here
			Sys.println("null");
		}
	}
}
