abstract class State { public final name:String; function new(n) name = n; }
class Idle extends State { public static final it = new Idle(); public static var other = new Idle(); function new() super("idle"); }
class M1 { public var state:State = Idle.it; public function new() {} }
class M2 { public var state:State; public function new() { state = Idle.other; } }
class M3 { public var state:State; public function new(a:Idle) { state = a; } }
class Main { static function main() { var s:State = Idle.it; Sys.println(s.name); Sys.println(new M1().state.name); Sys.println(new M2().state.name); Sys.println(new M3(Idle.it).state.name); } }
