typedef Link = {
	v:Int,
	?next:Link
};

class Holder<T> {
	public var link:Link;
	public var value:T;

	public function new(link:Link, value:T) {
		this.link = link;
		this.value = value;
	}
}

/** Generic functions and classes over record types that contain themselves (haxe_rust-nxq2). **/
class Main {
	static function id<T>(link:Link, v:T):T
		return v;

	static function links<T>(all:Array<Link>, pick:Link->T):Array<T>
		return [for (link in all) pick(link)];

	static function main():Void {
		var link:Link = {v: 1, next: {v: 2}};
		Sys.println(id(link, 2));
		Sys.println(id(link, "text"));
		var holder = new Holder(link, "held");
		Sys.println(holder.link.next.v + holder.value);
		Sys.println(links([link, link.next], l -> l.v * 10).join(","));
	}
}
