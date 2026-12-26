package reflaxe.rust.ast;

#if (macro || reflaxe_runtime)
import reflaxe.rust.ast.RustAST.RustGenericArgument;
import reflaxe.rust.ast.RustAST.RustGenericBound;
import reflaxe.rust.ast.RustAST.RustPath;
import reflaxe.rust.ast.RustAST.RustPathSegment;
import reflaxe.rust.ast.RustAST.RustTraitObject;
import reflaxe.rust.ast.RustAST.RustType;

/**
	Puts Rust types in place of type parameters, as rustc does when it makes a copy of generic code.

	Why
	- `Holder<H>` that makes a `Leaf<H->Null<H>>` has the Rust type `Leaf<fn(H) -> Option<H>>`. With `H = String` that
	  is an `Option<HxString>`. Applying `String` to the Haxe type first gives `Null<String>`, whose Rust type is only
	  `HxString`, because a text has its own null.

	What
	- `apply(type, given, nullOf)` replaces each plain path that names a key of `given`, at any depth, all at once.
	- `H::Null` is the type of `Null<H>` as a type argument (`HxNullable`). `nullOf` names it for the type given for `H`.

	How
	- Lifetimes, const arguments and the paths of types stay as they are.
**/
class RustTypeSubstitution {
	public static function apply(type:RustType, given:Map<String, RustType>, nullOf:RustType->RustType):RustType {
		return switch (type) {
			case RNamed(path):
				var name = path.plainRelativeIdentifierName();
				var ofNull = path.plainRelativeMemberOwner("Null");
				if (name != null && given.exists(name))
					given.get(name);
				else if (ofNull != null && given.exists(ofNull))
					nullOf(given.get(ofNull));
				else
					RNamed(applyPath(path, given, nullOf));
			case RBorrow(inner, mutable, lifetime): RBorrow(apply(inner, given, nullOf), mutable, lifetime);
			case RTuple(elements): RTuple([for (element in elements) apply(element, given, nullOf)]);
			case RSlice(element): RSlice(apply(element, given, nullOf));
			case RArray(element, length): RArray(apply(element, given, nullOf), length);
			case RTraitObject(object):
				RTraitObject(RustTraitObject.of([
					for (bound in object)
						switch (bound) {
							case GenericTraitBound(path): GenericTraitBound(applyPath(path, given, nullOf));
							case GenericRelaxedSized | GenericLifetimeBound(_): bound;
						}
				]));
			case RUnit | RBool | RI32 | RF64 | RString: type;
		};
	}

	static function applyPath(path:RustPath, given:Map<String, RustType>, nullOf:RustType->RustType):RustPath {
		return path.withSegments([
			for (segment in path)
				switch (segment.argumentStyle) {
					case PathArgumentsNone: segment;
					case PathArgumentsAngle:
						RustPathSegment.angleIdentifier(segment.identifier, [
							for (index in 0...segment.genericArgumentCount)
								switch (segment.genericArgumentAt(index)) {
									case GenericType(type): GenericType(apply(type, given, nullOf));
									case GenericBinding(name, type): GenericBinding(name, apply(type, given, nullOf));
									case argument: argument;
								}
						]);
					case PathArgumentsParenthesized:
						RustPathSegment.parenthesized(segment.identifier.name, [for (index in 0...segment.inputTypeCount) apply(segment.inputTypeAt(index), given, nullOf)],
							segment.outputType == null ? null : apply(segment.outputType, given, nullOf));
				}
		]);
	}
}
#end
