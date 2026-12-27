/** `dynamic function onData` is one value until the program assigns another, as `haxe.http.HttpBase` expects. **/
class Request {
	final empty:String->Void;

	public function new() {
		empty = onData;
	}

	public dynamic function onData(text:String):Void {}

	public dynamic function onError(text:String):Void
		Sys.println("error " + text);

	public function listens():Bool
		return !Reflect.compareMethods(onData, empty);
}

class Loud extends Request {
	override dynamic function onError(text:String):Void
		Sys.println("LOUD " + text);
}

@:rustDerive("PartialEq")
class Hooked {
	public final id:Int;

	public function new(id:Int)
		this.id = id;

	public dynamic function hook():Int
		return id;
}

class Main {
	static function main() {
		var request = new Request();
		Sys.println(request.listens());
		var before = request.onData;
		request.onData = text -> Sys.println("got " + text);
		Sys.println(request.listens() + " " + Reflect.compareMethods(request.onData, before));
		request.onData("x");
		request.onData = before;
		Sys.println(request.listens() + " " + Reflect.compareMethods(request.onData, before));

		var loud = new Loud();
		var base:Request = loud;
		Sys.println(loud.listens() + " " + Reflect.compareMethods(base.onError, loud.onError));
		Sys.println(Reflect.compareMethods(loud.onError, request.onError));
		var handlers = [loud.onError, request.onError];
		loud.onError = text -> Sys.println("new " + text);
		for (handler in handlers)
			handler("e");
		base.onError("f");

		var hooked = new Hooked(4);
		Sys.println(Reflect.compareMethods(hooked.hook, hooked.hook) + " " + hooked.hook());

		var http = new haxe.http.HttpBase("http://localhost");
		Sys.println(Reflect.compareMethods(http.onData, http.onData));
	}
}
