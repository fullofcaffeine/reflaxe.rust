class Countdown { var n:Int; public function new(n) this.n = n; public function hasNext() return n > 0; public function next() return n--; }
class Main { static function main() { for (i in new Countdown(2)) Sys.println(i); Sys.println([for (i in new Countdown(4)) i]); var c = new Countdown(3); for (i in c) { if (i == 2) break; } Sys.println(c.next()); } }
