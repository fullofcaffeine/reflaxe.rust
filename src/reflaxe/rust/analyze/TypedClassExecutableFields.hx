package reflaxe.rust.analyze;

import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.rust.naming.RustNaming;

/**
	Lists every class field that can own executable typed Haxe code.

	Why / What / How
	- Haxe stores a constructor separately from ordinary instance and static fields. Three early
	  analyzers previously copied their own loops, so some of them silently skipped constructor bodies.
	- This helper returns constructor, instance, and static fields in one deterministic order.
	- Callers still decide what facts to collect from each field; this helper owns only the complete
	  definition of which class slots can contain executable source.
**/
class TypedClassExecutableFields {
	/** The name of the method that holds the code of `static function __init__()`. **/
	public static inline final START_METHOD = "hx_class_init";

	/** Whether a class's `__init__` runs. The compiler answers it: only a program's own classes start this way. **/
	public static var startsItself:ClassType->Bool = _ -> false;

	/**
		`static function __init__()` as an ordinary static method, or null for a class without one.

		Why / What / How
		- Haxe runs it once before `main`, after the static variables of its class, and keeps it apart from the
		  class's methods (`ClassType.init`). Every pass that reads methods would miss it.
		- As a method, the same passes and the same lowering treat it. `main` calls it (`staticStartStatements`).
	**/
	public static function startMethod(classType:ClassType):Null<ClassField> {
		var body = classType.init;
		if (body == null || !startsItself(classType))
			return null;
		var type = TFun([], Context.getType("Void"));
		var method:TypedExpr = {expr: TFunction({args: [], t: Context.getType("Void"), expr: body}), t: type, pos: body.pos};
		return {
			name: startMethodName(classType),
			type: type,
			isPublic: true,
			isExtern: false,
			isFinal: false,
			isAbstract: false,
			params: [],
			meta: NO_META,
			kind: FMethod(MethNormal),
			expr: () -> method,
			pos: classType.pos,
			doc: null,
			overloads: NO_OVERLOADS
		};
	}

	/** `START_METHOD`, or a longer name when the class has a method with that Rust name (`hxClassInit`). **/
	static function startMethodName(classType:ClassType):String {
		var taken = [for (field in classType.statics.get().concat(classType.fields.get())) RustNaming.snakeIdent(field.name)];
		var name = START_METHOD;
		var number = 2;
		while (taken.contains(name))
			name = START_METHOD + number++;
		return name;
	}

	/** The static fields of a class, with the method that holds its `__init__`. **/
	public static function statics(classType:ClassType):Array<ClassField> {
		var start = startMethod(classType);
		return start == null ? classType.statics.get() : classType.statics.get().concat([start]);
	}

	static final NO_META:MetaAccess = {
		get: () -> [],
		extract: _ -> [],
		add: (_, _, _) -> {},
		remove: _ -> {},
		has: _ -> false
	};

	static final NO_OVERLOADS:Ref<Array<ClassField>> = {get: () -> [], toString: () -> ""};

	public static function collect(classType:ClassType):Array<ClassField> {
		if (classType == null)
			return [];
		var fields:Array<ClassField> = [];
		if (classType.constructor != null) {
			var constructor = classType.constructor.get();
			if (constructor != null)
				fields.push(constructor);
		}
		var instanceFields = classType.fields.get();
		if (instanceFields != null)
			for (field in instanceFields)
				if (field != null)
					fields.push(field);
		var staticFields = classType.statics.get();
		if (staticFields != null)
			for (field in staticFields)
				if (field != null)
					fields.push(field);
		var start = startMethod(classType);
		if (start != null)
			fields.push(start);
		return fields;
	}
}
