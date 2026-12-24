// substr and substring with negative and large positions (haxe_rust-8gha).
class Main { static function main() {
 for (s in ["aGk=", "é€😀x", ""]) { for (p in [-9, -2, -1, 0, 1, 2, 9]) { Sys.print("[" + s.substr(p) + "]"); for (l in [-9, -3, -2, -1, 0, 1, 2, 9]) Sys.print(s.substr(p, l) + "|"); for (e in [-1, 0, 1, 2, 9]) Sys.print(s.substring(p, e) + ","); } Sys.println(""); }
} }
