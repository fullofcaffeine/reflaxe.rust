// Text appended to untyped values (haxe_rust-q2d0).
class Main { static function main() { var words:Dynamic = ["a", 1]; words[0] += "b"; words[1] += "c"; Sys.println(words); var d:Dynamic = "a"; d += "b"; d += 1; Sys.println(d); var n:Dynamic = 1; n += "x"; Sys.println(n); var s = "s"; s += words[0]; Sys.println(s); // dynamic-usage-guard: allow the test holds untyped values
 var rec = {f: d}; rec.f += "z"; Sys.println(rec.f); } }
