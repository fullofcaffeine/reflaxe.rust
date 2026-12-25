abstract Bag(Array<String>) from Array<String> { public function keyValueIterator() return this.keyValueIterator(); }
class Main { static function main() { var b:Bag = ["x", "y"]; for (i => s in b) Sys.println(i + s); var t = 0; for (i => _ in b) t += i; Sys.println(t); } }
