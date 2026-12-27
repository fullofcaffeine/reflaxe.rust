abstract Tree(Map<String, Tree>) from Map<String, Tree> { public function count():Int return Lambda.count(this); }
class Main { static function main() { var a:Tree = new Map<String, Tree>(); var b:Tree = ["x" => a]; Sys.println(b.count()); } }
