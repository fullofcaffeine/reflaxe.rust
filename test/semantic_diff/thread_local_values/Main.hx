import sys.thread.*;
class Main { static function main() {
	var tls = new Tls<Array<Int>>(); tls.value = [1]; var lock = new Lock(); var got = "";
	Thread.create(() -> { got = tls.value == null ? "none" : "some"; tls.value = [2, 3]; lock.release(); }); lock.wait(); Sys.println(got + tls.value.length);
	var d = new Deque<String>(); d.add("a"); d.push("b"); Sys.println(d.pop(false) + d.pop(true)); Sys.println(d.pop(false) == null);
} }
