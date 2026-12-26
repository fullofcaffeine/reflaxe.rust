class View { public var name:String; public function new(n) name = n; }
class Button extends View {}
class Icon extends Button {}
class Label extends View {}
class Main {
  static function main() {
    var i = new Icon("ico");
    var types:Array<Class<View>> = [View, Button, Icon, Label];
    for (t in types) { var h = Std.downcast((i : View), t); Sys.println(h == null ? "-" : h.name); }
    for (t in types) Sys.println(Std.isOfType((i : View), t) + " " + Std.isOfType(i, t));
    var v:View = i;
    for (t in types) { var h = Std.downcast(v, t); Sys.println(h == null ? "-" : h.name); }
  }
}
