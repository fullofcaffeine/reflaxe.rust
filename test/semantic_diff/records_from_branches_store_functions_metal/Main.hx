enum Token { TOp(s:String); TNum(n:Int); }
typedef Rule = { name:String, make:String->Null<Token>, ?ratio:Int->Float }
class Main {
	static function parse(text:String):Token return TNum(text.length);
	static function twice(value:Int):Int return value * 2;
	static function use(rule:Rule):Void Sys.println(rule.name + Std.string(rule.make("seven")) + (rule.ratio == null ? "-" : Std.string(rule.ratio(2) / 8)));
	static function pick(first:Bool):Rule return first ? {name: "a", make: TOp, ratio: twice} : {name: "b", make: parse};
	static function choose(n:Int):Rule {
		return switch (n) {
			case 0: {name: "s0", make: TOp};
			case 1:
				var name = "s1";
				{name: name, make: parse, ratio: twice};
			case _: if (n > 5) {name: "big", make: TOp}; else {name: "small", make: parse};
		}
	}
	static function safe(fail:Bool):Rule return try { if (fail) throw "no"; {name: "tried", make: TOp}; } catch (e:String) {name: "caught " + e, make: parse, ratio: twice};
	static function main() {
		use(pick(true));
		use(pick(false));
		for (n in [0, 1, 3, 9]) use(choose(n));
		use(safe(false));
		use(safe(true));
		var flag = Std.parseInt("4") == 4;
		var local:Rule = flag ? {name: "local", make: parse} : {name: "other", make: TOp};
		use(local);
		local = if (flag) {name: "again", make: TOp}; else {name: "never", make: parse};
		use(local);
		use(flag ? {name: "argument", make: TOp, ratio: twice} : local);
		var list:Array<Rule> = [for (i in 0...3) i == 0 ? {name: "zero", make: TOp} : {name: "item" + i, make: parse}];
		for (rule in list) use(rule);
		var nested:{rule:Rule} = {rule: flag ? {name: "nested", make: parse} : {name: "x", make: TOp}};
		use(nested.rule);
		var byName:Map<String, Rule> = ["k" => (flag ? {name: "mapped", make: TOp} : {name: "y", make: parse})];
		use(byName["k"]);
	}
}
