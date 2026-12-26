class Main {
	static function main() {
		var t = "xyz";
		Sys.println(t.charAt({ t = "abc"; 1; }) + t);
		Sys.println(t.substr({ t = "hello"; 1; }, 2) + t);
		Sys.println(t.indexOf({ t = "l"; "l"; }) + t);
		var c = t.charCodeAt({ t = "A"; 0; });
		Sys.println(c + t);
	}
}
