interface Problem {
	function code():Int;
}

class Fault {
	public var id:Int;

	public function new(id:Int)
		this.id = id;

	public function text():String
		return "fault" + id;
}

class Leak extends Fault implements Problem {
	public function code():Int
		return id * 10;

	override public function text():String
		return "leak" + id;
}

class Flood extends Leak {
	public function depth():Int
		return id + 1;
}

class Detail<T> extends Fault {
	public var value:T;

	public function new(id:Int, value:T) {
		super(id);
		this.value = value;
	}

	override public function text():String
		return "detail " + value;
}

class Broken extends haxe.Exception {
	public function part():String
		return "part of " + message;
}

/** A thrown object is caught by any of its classes, whichever type it was thrown as (haxe_rust-d51p). **/
class Main {
	static function throwFault(fault:Fault):Int
		throw fault;

	static function throwProblem(problem:Problem):Int
		throw problem;

	static function throwException(error:haxe.Exception):Int
		throw error;

	static function kind(run:Void->Int):String {
		return try {
			"none" + run();
		} catch (flood:Flood) {
			"flood " + flood.depth();
		} catch (problem:Problem) {
			"problem " + problem.code();
		} catch (fault:Fault) {
			fault.text();
		} catch (broken:Broken) {
			broken.part();
		} catch (other:haxe.Exception) {
			"other " + other.message;
		}
	}

	static function main():Void {
		Sys.println(kind(() -> throwFault(new Flood(1))));
		Sys.println(kind(() -> throwFault(new Leak(2))));
		Sys.println(kind(() -> throwFault(new Fault(3))));
		Sys.println(kind(() -> throwFault(new Detail(4, "text"))));
		Sys.println(kind(() -> throwProblem(new Flood(5))));
		Sys.println(kind(() -> throwProblem(new Leak(6))));
		Sys.println(kind(() -> throwException(new Broken("engine"))));
		Sys.println(kind(() -> throwException(new haxe.Exception("plain"))));
		Sys.println(kind(() -> throw "words"));
		Sys.println(kind(() -> throw new Flood(7)));

		var original:Fault = new Leak(8);
		try {
			throw original;
		} catch (caught:Leak) {
			Sys.println((caught : Fault) == original);
			caught.id = 9;
		}
		Sys.println(original.id);

		try {
			try {
				throwFault(new Fault(10));
			} catch (leak:Leak) {
				Sys.println("wrong");
			}
		} catch (fault:Fault) {
			Sys.println("outer " + fault.id);
		}
	}
}
