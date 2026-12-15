package reflaxe.rust;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;

/**
	Tunes the Haxe process's garbage collector on request (haxe_rust-96se).

	Why
	- Haxe 4.3.7 leaves the OCaml garbage collector at its defaults: a minor heap of 256k words (2 MiB)
	  and `space_overhead` 120. A codex-hxrust compile allocates about 25 GB in that small minor heap,
	  and collection was over a third of all CPU samples of a cold compile.
	- With a 4M-word (32 MiB) minor heap and `space_overhead` 200, a first compile used 5–7% fewer
	  instructions and 9–17% less CPU time on hello, particles and codex-hxrust, with the same output and
	  peak memory within 100 MB. The measurements are in docs/defines-reference.md under `reflaxe_rust_gc`.

	What
	- By default the compiler leaves the collector alone. OCaml 5 can abort when reserving virtual
	  address space for a larger minor heap, and a shared server also serves unrelated projects.
	- With `-D reflaxe_rust_gc`, `tune()` raises the minor heap to `defaultMinorHeapWords` and `space_overhead` to
	  `defaultSpaceOverhead`, and never lowers a value that is already larger (for example one set with
	  `OCAMLRUNPARAM`).
	- `-D reflaxe_rust_gc=off` leaves the collector unchanged. `-D reflaxe_rust_gc=<minor heap words>,<space
	  overhead>` sets exactly those two values, for measurements: plain decimal numbers, a minor heap of at
	  most 2^28 words and a space overhead of at most 10000.
	- `describe()` names the settings in effect, for the `reflaxe_rust_phase_times` report.

	How
	- `eval.vm.Gc.set` changes the whole process. Later requests inherit those values until another
	  request changes them or the server restarts. Omitting the define or using `off` leaves them in place.
	- Any other define value is a compile error, so a mistyped value does not silently keep the defaults.
**/
class CompilerGc {
	public static inline final defaultMinorHeapWords = 4 * 1024 * 1024;
	public static inline final defaultSpaceOverhead = 200;

	/** Upper bounds for exact values: larger ones would overflow eval's 32-bit ints or stop major collection. **/
	static inline final maxMinorHeapWords = 1 << 28;

	static inline final maxSpaceOverhead = 10000;

	public static function tune():Void {
		#if eval
		var setting = Context.definedValue("reflaxe_rust_gc");
		if (setting == null || setting == "off")
			return;
		var control = eval.vm.Gc.get();
		var minorHeapWords = defaultMinorHeapWords;
		var spaceOverhead = defaultSpaceOverhead;
		var exact = setting != "" && setting != "1";
		if (exact) {
			// Digits only: `Std.parseInt` would read `4M` (as in OCAMLRUNPARAM) as 4.
			var parts = [for (part in setting.split(",")) StringTools.trim(part)];
			var digits = ~/^[0-9]{1,9}$/;
			var valid = parts.length == 2 && digits.match(parts[0]) && digits.match(parts[1]);
			var parsedMinor = valid ? Std.parseInt(parts[0]) : null;
			var parsedOverhead = valid ? Std.parseInt(parts[1]) : null;
			if (parsedMinor == null || parsedOverhead == null || parsedMinor <= 0 || parsedOverhead <= 0
				|| parsedMinor > maxMinorHeapWords || parsedOverhead > maxSpaceOverhead)
				Context.fatalError('-D reflaxe_rust_gc expects `off` or `<minor heap words>,<space overhead>` (got `$setting`)',
					Context.currentPos());
			minorHeapWords = parsedMinor;
			spaceOverhead = parsedOverhead;
		} else {
			if (control.minor_heap_size > minorHeapWords)
				minorHeapWords = control.minor_heap_size;
			if (control.space_overhead > spaceOverhead)
				spaceOverhead = control.space_overhead;
		}
		if (control.minor_heap_size == minorHeapWords && control.space_overhead == spaceOverhead)
			return;
		control.minor_heap_size = minorHeapWords;
		control.space_overhead = spaceOverhead;
		eval.vm.Gc.set(control);
		#end
	}

	public static function describe():String {
		#if eval
		var control = eval.vm.Gc.get();
		return 'minor heap ${control.minor_heap_size} words, space overhead ${control.space_overhead}';
		#else
		return "not the eval interpreter";
		#end
	}
}
#end
