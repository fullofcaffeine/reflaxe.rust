import haxe.ds.StringMap;

/**
	Contract for dead-code elimination of the framework's own standard library (haxe_rust-q598) and for
	boxing Strings into Dynamic (haxe_rust-mghj).

	- Only the map kind the program uses (StringMap and its storage helper) is emitted; the IntMap,
	  ObjectMap, and EnumValueMap modules and helpers are not.
	- Framework classes reached through interfaces, Std.isOfType, typed framework calls, and reflection by
	  name keep working after their unused members are removed.
	- A @:keep class without fields is kept and declared under -dce full.
	- A String concatenation boxed into Dynamic has no runtime null branch; a nullable String keeps it.
	- A `(get, null)` property assigned only in the constructor keeps its storage after its unused getter
	  is removed (sys.thread.FixedThreadPool.threadsCount has this shape). So does one written by a
	  subclass, one written through another receiver, and a `(null, set)` property read directly after
	  its unused setter is removed.
**/
interface Greeter {
	function greet():String;
}

class Hello implements Greeter {
	public function new() {}

	public function greet():String {
		return "hi from interface";
	}
}

/** Reached only by name through reflection, so it carries @:keep. **/
@:keep class KeptByName {
	public function new() {}
}

/** Kept without physical fields: under -dce full Haxe keeps it without marking it used. **/
@:keep class KeptMarker {}

/** Under -dce full the unused getter is removed; the constructor's assignment still needs the field. **/
class Sized {
	public var size(get, null):Int;

	function get_size():Int {
		return size;
	}

	public function new(size:Int) {
		// A leading check keeps the assignment out of the struct literal, as in FixedThreadPool.
		if (size < 0)
			throw "negative size";
		this.size = size;
	}

	public function label():String {
		return "sized";
	}
}

class SizedBase {
	public var base(get, null):Int;

	function get_base():Int {
		return base;
	}

	public function new() {}
}

/** The only write to the inherited property is in this subclass's constructor. **/
class SizedSub extends SizedBase {
	public function new(n:Int) {
		super();
		if (n < 0)
			throw "negative base";
		this.base = n;
	}

	public function label():String {
		return "sub";
	}
}

/** The property is written through a receiver other than `this`, from a static and an instance method. **/
class Copier {
	public var w(get, null):Int;

	function get_w():Int {
		return w;
	}

	public function new() {}

	public static function make():Copier {
		var o = new Copier();
		o.w = 4;
		return o;
	}

	public function copyTo(o:Copier):String {
		o.w = 2;
		return "copier";
	}
}

/** Only a direct read remains once the unused setter is removed. **/
class SetOnly {
	public var v(null, set):Int;

	function set_v(n:Int):Int {
		return v = n;
	}

	public function new() {}

	public function differsFrom(other:Int):Bool {
		return v != other;
	}
}

class Main {
	static function main() {
		var counts = new StringMap<Int>();
		counts.set("a", 1);
		Sys.println(counts.get("a"));

		var greeter:Greeter = new Hello();
		Sys.println(greeter.greet());

		var boxedMap:Dynamic = counts; // dynamic-usage-guard: allow Exercise Std.isOfType on a framework class at a real Dynamic boundary.
		Sys.println(Std.isOfType(boxedMap, StringMap));

		// A typed framework call: dead-code elimination must keep the members it uses.
		Sys.println(haxe.Int64.toStr(haxe.Int64.make(1, 2)));

		Sys.println(Type.resolveClass("KeptByName") != null);

		var label:Dynamic = "count=" + counts.get("a"); // dynamic-usage-guard: allow Exercise boxing a non-null String concatenation into Dynamic.
		Sys.println(label);

		var maybe:Null<String> = Sys.args().length > 5 ? "unexpected" : null;
		var boxedMaybe:Dynamic = maybe; // dynamic-usage-guard: allow Exercise boxing a nullable String into Dynamic.
		Sys.println(boxedMaybe == null);

		Sys.println(new Sized(3).label());
		Sys.println(new SizedSub(2).label());
		var copier = Copier.make();
		Sys.println(copier.copyTo(copier));
		Sys.println(new SetOnly().differsFrom(12345));
	}
}
