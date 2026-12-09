import haxe.macro.Context;
import haxe.macro.Expr;

/** Expands to two `Sink.take` calls that both carry the macro call's position. **/
class Boxes {
	public static macro function two(flag:Expr):Expr {
		var pos = Context.currentPos();
		var one:Expr = {expr: EConst(CInt("1")), pos: pos};
		var two:Expr = {expr: EConst(CInt("2")), pos: pos};
		return macro @:pos(pos) {
			Sink.take($one);
			if ($flag)
				Sink.take($two);
		};
	}
}
