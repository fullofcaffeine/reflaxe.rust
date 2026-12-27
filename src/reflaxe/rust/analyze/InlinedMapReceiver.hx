package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import haxe.macro.TypeTools;

/**
	Gives the local that Haxe creates for an inlined `map[key]` the map's own class as its type
	(haxe_rust-x7n5).

	Why
	- Haxe inlines a read or write of a map that is not a plain local as
	  `{ var temporary = object.map; temporary.get(key); }`. It declares `temporary` as the interface `haxe.IMap`, but
	  casts it to the class, such as `StringMap`, at every use. Lowered as written, the local is a trait
	  object that the class's functions do not accept.

	What
	- Within one statement list, such a local is declared with the type of its initial value and used
	  without the cast. The call then needs no trait object. Statements without such a local are returned
	  unchanged (the same array).
	- A local with a use that is not such a cast is left alone, so an `IMap` variable that the user
	  declared keeps its meaning, also when it is assigned again.
**/
class InlinedMapReceiver {
	public static function withConcreteTypes(statements:Array<TypedExpr>):Array<TypedExpr> {
		var out:Null<Array<TypedExpr>> = null;
		for (index in 0...statements.length) {
			var current = out == null ? statements : out;
			switch (current[index].expr) {
				case TVar(local, init) if (init != null && isMapInterface(local.t)):
					var concrete = mapClassName(init.t);
					if (concrete == null)
						continue;
					var uses = 0;
					var allConcrete = true;
					function scan(expression:TypedExpr):Void {
						switch (expression.expr) {
							case TCast({expr: TLocal(used)}, null) if (used.id == local.id && mapClassName(expression.t) == concrete):
								uses++;
							case TLocal(used) if (used.id == local.id):
								allConcrete = false;
							case _:
								TypedExprTools.iter(expression, scan);
						}
					}
					for (later in index + 1...current.length)
						scan(current[later]);
					if (uses == 0 || !allConcrete)
						continue;
					var typed = withType(local, init.t);
					function retype(expression:TypedExpr):TypedExpr {
						return switch (expression.expr) {
							case TCast({expr: TLocal(used)}, null) if (used.id == local.id): {expr: TLocal(typed), pos: expression.pos, t: init.t};
							case _: TypedExprTools.map(expression, retype);
						};
					}
					out = current.copy();
					out[index] = {expr: TVar(typed, init), pos: current[index].pos, t: current[index].t};
					for (later in index + 1...out.length)
						out[later] = retype(out[later]);
				case _:
			}
		}
		return out == null ? statements : out;
	}

	/** The same local with another type. **/
	public static function withType(local:TVar, type:Type):TVar
		return {
			id: local.id,
			name: local.name,
			t: type,
			capture: local.capture,
			extra: local.extra,
			meta: local.meta,
			isStatic: local.isStatic
		};

	static function isMapInterface(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(_.get() => {pack: ["haxe"], name: "IMap"}, _): true;
			case _: false;
		};
	}

	static function mapClassName(type:Type):Null<String> {
		return switch (OpenMapValue.follow(type)) {
			case TInst(_.get() => owner, _) if (!owner.isInterface && OpenMapValue.isMapClass(owner)): owner.name;
			case _: null;
		};
	}
}
#end
