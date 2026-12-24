// Map.copy keeps the class of its map (haxe_rust-p906.1).
class Main { static function main() { var m = [3 => "c", 1 => "a"]; var c = m.copy(); c.remove(1); Sys.println(m.exists(1) + " " + c.exists(1)); var s = ["a" => 1]; Sys.println(s.copy().get("a")); var d:Map<Int, String> = m.copy(); Sys.println(d.get(3)); } }
