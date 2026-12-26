class Main {
	static function run<K>(m:Map<K, Int>, use:Map<K, Int>->Void):Void use(m);
	static function main() {
		run(["a" => 1], m -> Sys.println(m.get("a")));
		run([2 => 1], m -> Sys.println(m.get(2)));
	}
}
