package reflaxe.rust.analyze;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;

/**
	Tells a definition that refers to itself with other arguments from a type that is only nested in its
	own arguments (haxe_rust-gku6).

	Why
	- A walk over a type's stored parts must stop at `typedef Grow<T> = {next:Grow<Array<T>>}`: every step
	  meets `Grow` with a larger argument, without end.
	- `Map<String, Map<String, Int>>` also meets `Map` inside `Map` with other arguments, but it is an
	  ordinary finite type.

	What
	- `refersToItselfDifferently` answers for one complete type. Callers ask only after their own walk has
	  met a definition a second time, so programs without such types pay nothing.

	How
	- The arguments of a definition are walked before its content. Everything that was only nested is then
	  finished when the content is walked, so a definition that is still open and appears with other
	  arguments refers to itself.
	- This also reports a finite type that refers to itself with other arguments, such as
	  `typedef Tree<T> = {v:T, ?meta:Tree<String>}`. Used on its own, `Tree<Int>` compiles; inside another
	  nested type it is rejected. That is safe, but stricter than needed.
	- The same definition with the same arguments is not reported: Rust stores it behind a reference.
**/
class TypeNesting {
	public static function refersToItselfDifferently(type:Type):Bool {
		var identity = RepresentationTypeAnalyzer.traversalIdentityFactory();
		var seen:Map<String, Bool> = [];
		var open:Map<String, Bool> = [];

		function walk(current:Type):Bool {
			if (current == null)
				return false;
			var key = identity(current);
			if (seen.exists(key))
				return false;
			var parameters:Array<Type> = [];
			var definition:Null<String> = null;
			switch (current) {
				case TType(typeRef, arguments):
					parameters = arguments;
					definition = "typedef:" + typeRef.toString();
				case TAbstract(abstractRef, arguments):
					parameters = arguments;
					definition = "abstract:" + abstractRef.toString();
				case _:
			}
			// Checked before the arguments: those of a growing type are new at every step.
			if (definition != null && open.exists(definition))
				return true;
			if (Lambda.exists(parameters, walk))
				return true;
			seen.set(key, true);
			if (definition != null)
				open.set(definition, true);
			if (Lambda.exists(content(current), walk))
				return true;
			if (definition != null)
				open.remove(definition);
			return false;
		}
		return walk(type);
	}

	/** The stored parts of a type; for an abstract that is not built in, what it stands for. **/
	static function content(type:Type):Array<Type> {
		return switch (type) {
			case TAbstract(_.get() => definition, parameters) if (!definition.meta.has(":coreType") && definition.type != null):
				[TypeTools.applyTypeParameters(definition.type, definition.params, parameters)];
			case _: RepresentationDecisionAnalyzer.directTypeChildren(type);
		};
	}
}
#end
