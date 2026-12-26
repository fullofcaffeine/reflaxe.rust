/** A record that mentions a type parameter, as the value of a map in a generic class. **/
class Stock<K:{final id:String;}> {
	final items = new Map<String, {item:K, count:Int}>();

	public function new() {}

	public function add(item:K, count = 1):Stock<K> {
		var held = items.get(item.id);
		if (held == null)
			items.set(item.id, {item: item, count: count});
		else
			held.count += count;
		return this;
	}

	public function total():Int {
		var total = 0;
		for (held in items)
			total += held.count;
		return total;
	}

	public function find(accept:K->Bool):Null<K> {
		for (held in items)
			if (accept(held.item))
				return held.item;
		return null;
	}
}

class Main {
	static function main() {
		var stock = new Stock<{final id:String; final label:String;}>();
		stock.add({id: "sword", label: "Sword"}).add({id: "bow", label: "Bow"}, 3).add({id: "sword", label: "Other"}, 2);
		Sys.println(stock.total());
		var found = stock.find(item -> item.id == "sword");
		Sys.println(found == null ? "none" : found.label);
		Sys.println(stock.find(item -> item.label == "Other") == null);
	}
}
