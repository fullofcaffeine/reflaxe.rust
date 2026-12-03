typedef Score = {
	var total:Float;
	var count:Int;
	var name:String;
	var ?best:Float;
	var ?done:Bool;
}

/**
	A Dynamic value (here from parsed JSON) stored into a typed anonymous-object field is converted to the
	field's type, as a typed local converts it: Int to Float, null to an absent optional value, and a
	JSON string to a Haxe String (haxe_rust-10zy).
**/
class Main {
	static function makeScore(data:Dynamic):Score { // dynamic-usage-guard: allow the fixture stores parsed-JSON Dynamic values into typed fields
		return {total: data.n, count: data.n, name: data.s, best: data.f, done: data.yes};
	}

	static function main() {
		var data:Dynamic = haxe.Json.parse('{"n": 3, "f": 2.5, "s": "hi", "z": null, "yes": true}'); // dynamic-usage-guard: allow the fixture stores parsed-JSON Dynamic values into typed fields
		var record:{?score:Float, ?count:Int, ?name:String, ?flag:Bool} = {};
		record.score = data.n;
		record.count = data.n;
		record.name = data.s;
		record.flag = data.yes;
		Sys.println(record.score + " " + record.count + " " + record.name + " " + record.flag);
		record.score = data.z;
		record.name = data.z;
		record.flag = data.z;
		Sys.println(record.score + " " + record.name + " " + record.flag);

		var req:{score:Float, count:Int, name:String} = {score: data.n, count: data.n, name: data.s};
		Sys.println(req.score + " " + req.count + " " + req.name);
		req.score = data.f;
		Sys.println(req.score * 2);

		var lit:{?score:Float} = {score: data.n};
		Sys.println(lit.score);

		var score = makeScore(data);
		Sys.println(score.total / 2 + " " + score.count + " " + score.name.toUpperCase() + " " + score.best + " " + score.done);
		score.total = data.f;
		score.best = data.z;
		Sys.println(score.total + " " + score.best);
		var scores = [makeScore(data), score];
		var sum = 0.0;
		for (s in scores)
			sum += s.total;
		Sys.println(sum);

		// The assignment's own value is the converted field value.
		var holder:{?score:Float, ?name:String, total:Float} = {total: 1.0};
		var assignedScore:Null<Float> = holder.score = data.f;
		Sys.println(assignedScore + " " + holder.score);
		var assignedTotal:Float = holder.total = data.n;
		Sys.println(assignedTotal * 2 + " " + holder.total);
		var assignedName:String = holder.name = data.s;
		Sys.println(assignedName + " " + holder.name);
	}
}
