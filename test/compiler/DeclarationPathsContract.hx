#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.rust.DeclarationPaths;
import reflaxe.rust.analyze.RepresentationTypeAnalyzer;

/**
	Compile-time contract for reading declaration names by printed path (haxe_rust-cddt.1).

	Why
	- `DeclarationPaths` remembers a declaration's name by its printed path, so type keys and
	  representation fingerprints do not copy declarations. A constant type argument (`Tag<"tring">`)
	  is a class that prints `String`, like the real `String`. Remembering `String` there would give
	  both the same name and the same traversal identity.

	What
	- `run(fixture)` waits until typing has finished, starts `DeclarationPaths` over every typed
	  declaration, and prints one row per fact for the static `pair` field of `fixture`. Its second type
	  argument is `String`; when its first is a class with a constant argument, that argument is checked
	  too. The JavaScript test compares the rows.

	How
	- `String` is read first, so a remembered name would be in place before the second class is read.
**/
@:access(reflaxe.rust.analyze.RepresentationTypeAnalyzer)
class DeclarationPathsContract {
	static var checked = false;

	public static function run(fixture:String):Void {
		Context.onAfterTyping(types -> {
			if (checked)
				return;
			checked = true;
			DeclarationPaths.start(types);
			var holder:Null<ClassType> = null;
			for (type in types)
				switch (type) {
					case TClassDecl(classRef) if (classRef.toString() == fixture):
						holder = classRef.get();
					case _:
				}
			if (holder == null)
				throw 'fixture class $fixture was not typed';
			var pairType:Null<Type> = null;
			for (field in holder.statics.get())
				if (field.name == "pair")
					pairType = field.type;
			var parameters = switch (pairType) {
				case TInst(_, parameters) if (parameters.length == 2): parameters;
				case _: throw "fixture field `pair` must be a two-parameter class";
			};
			var stringType = parameters[1];
			var constArgument:Null<Type> = switch (parameters[0]) {
				case TInst(_, [argument]): argument;
				case _: null;
			};
			var stringRef = classRefOf(stringType);
			Sys.println("remember-string|" + DeclarationPaths.canRemember("C", "String"));
			var stringName = DeclarationPaths.ofClass(stringRef);
			var stringAgain = DeclarationPaths.ofClass(stringRef);
			Sys.println("string|" + stringName.module + "|" + stringName.packPath + "|" + stringName.name + "|remembered=" + (stringName == stringAgain));
			if (constArgument != null) {
				var constRef = classRefOf(constArgument);
				var constName = DeclarationPaths.ofClass(constRef);
				Sys.println("const-argument|" + constRef.toString() + "|" + constName.module + "|" + constName.name);
				var identity = RepresentationTypeAnalyzer.traversalIdentityFactory();
				Sys.println("distinct-identities|" + (identity(stringType) != identity(constArgument)));
			}
			DeclarationPaths.reset();
		});
	}

	/**
		Prints the facts for an import alias and the private typedef whose path it shares: the alias is
		the type of `fixture`'s static `aliasId`, the private typedef that of `declpaths.AliasHolder`'s
		static `privateId`. The private typedef is read first.
	**/
	public static function runAlias(fixture:String):Void {
		Context.onAfterTyping(types -> {
			if (checked)
				return;
			checked = true;
			DeclarationPaths.start(types);
			var aliasRef = typedefRefOf(staticFieldType(types, fixture, "aliasId"));
			var privateRef = typedefRefOf(staticFieldType(types, "declpaths.AliasHolder", "privateId"));
			Sys.println("alias-path|" + aliasRef.toString() + "|same-as-private=" + (aliasRef.toString() == privateRef.toString())
				+ "|remember=" + DeclarationPaths.canRemember("T", aliasRef.toString()));
			var privateName = DeclarationPaths.ofTypedef(privateRef);
			Sys.println("private|" + privateName.module + "|" + privateName.name);
			var aliasName = DeclarationPaths.ofTypedef(aliasRef);
			Sys.println("alias|" + aliasName.module + "|" + aliasName.name);
			DeclarationPaths.reset();
		});
	}

	static function staticFieldType(types:Array<ModuleType>, classPath:String, fieldName:String):Type {
		for (type in types)
			switch (type) {
				case TClassDecl(classRef) if (classRef.toString() == classPath):
					for (field in classRef.get().statics.get())
						if (field.name == fieldName)
							return field.type;
				case _:
			}
		throw 'static field $classPath.$fieldName was not typed';
	}

	static function typedefRefOf(type:Type):Ref<DefType> {
		return switch (type) {
			case TType(typeRef, _): typeRef;
			case _: throw "fixture type must be a typedef";
		};
	}

	static function classRefOf(type:Type):Ref<ClassType> {
		return switch (type) {
			case TInst(classRef, _): classRef;
			case _: throw "fixture type must be a class";
		};
	}
}
#end
