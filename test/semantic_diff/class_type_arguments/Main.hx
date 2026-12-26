interface Counts { function count<T:View>(type:Class<T>):Int; }
class View implements Counts {
	public final kids:Array<View> = []; public final name:String;
	public function new(name:String) this.name = name;
	public function add(v:View):View { kids.push(v); return this; }
	public function count<T:View>(type:Class<T>):Int { var n = Std.isOfType(this, type) ? 1 : 0; for (k in kids) n += k.count(type); return n; }
	public function has<T:View>(type:Class<T>):Bool return count(type) > 0;
}
class Button extends View { public function new(n) super(n); }
class Panel extends View { public function new(n) super(n); override public function count<T:View>(type:Class<T>):Int return 100 + super.count(type); }
class Main {
	static function main() {
		var root:View = new Panel("root").add(new Button("a")).add(new Button("b"));
		Sys.println(root.count(Button)); Sys.println(root.has(Panel)); Sys.println(root.kids[0].count(View));
		var c:Counts = root; Sys.println(c.count(Panel)); Sys.println(new Panel("p").count(Button)); Sys.println(new Button("x").has(Button));
	}
}
