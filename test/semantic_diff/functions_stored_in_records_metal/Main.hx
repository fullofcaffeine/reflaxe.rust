enum Token { TNum(v:Float); TOp(op:String); TOpen; }
typedef Rule = { make:String->Null<Token> }
typedef Loose = { ?make:String->Null<Token>, ?ratio:Int->Float, any:Int->Dynamic } // dynamic-usage-guard: allow the test stores a function with an untyped result
class Holder { public var make:String->Null<Token>; public function new(make:String->Null<Token>) this.make = make; }
class Main {
	static function named(text:String):Token return TOp(text + "!");
	static function twice(value:Int):Int return value * 2;
	static function show(make:String->Null<Token>):Void Sys.println(make("x"));
	static function main() {
		show(TOp);
		show(named);
		show(new Holder(TOp).make);
		var local:String->Null<Token> = TOp;
		show(local);
		var list:Array<String->Null<Token>> = [TOp, named, (_:String) -> (null : Null<Token>)];
		for (make in list) show(make);
		var direct:String->Token = named;
		show(direct);
		var one:Rule = {make: named};
		show(one.make);
		one.make = TOp;
		show(one.make);
		var two:Rule = {make: direct};
		show(two.make);
		var many:Array<Rule> = [{make: TOp}, {make: named}];
		for (rule in many) show(rule.make);
		var nested:{rule:Rule, rules:Array<Rule>, named:Map<String, Rule>} = {rule: {make: TOp}, rules: [{make: named}, {make: TOp}], named: ["k" => {make: named}]};
		show(nested.rule.make);
		for (rule in nested.rules) show(rule.make);
		show(nested.named["k"].make);
		var loose:Loose = {make: TOp, ratio: twice, any: twice};
		show(loose.make);
		Sys.println(loose.ratio(4) / 3 > 2.6);
		Sys.println(loose.any(5));
		var empty:Loose = {any: (_:Int) -> (null : Null<Int>)};
		Sys.println(empty.make == null);
		empty.make = named;
		empty.ratio = twice;
		show(empty.make);
		Sys.println(empty.ratio(1) + 0.5);
		one.make = null;
		Sys.println(one.make == null);
	}
}
