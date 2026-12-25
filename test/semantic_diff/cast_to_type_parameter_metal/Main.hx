class Widget { public final id:Int; public function new(i) id = i; }
class Label extends Widget { public function text() return "L" + id; }
class Main { static function find<T:Widget>(a:Array<Widget>, c:Class<T>):Array<T> { var out:Array<T> = []; for (k in a) if (Std.isOfType(k, c)) out.push(cast k); return out; } static function main() { var a = [new Widget(1), new Label(2)]; Sys.println(find(a, Label).map(l -> l.text())); Sys.println(find(a, Widget).length); } }
