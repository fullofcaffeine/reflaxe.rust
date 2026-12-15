package reflaxe.rust.facts;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;

/**
	ClassShape

	Why
	- Dead-code elimination removes fields from framework std classes (marked `@:dce`) and, with
	  `-dce full`, from user classes, when no code uses them any more. The class is not typed again, but
	  its Rust loses the field (risk R2 in docs/incremental-generation.md), and so can the Rust of every
	  class that read its member list: subclasses (they repeat inherited methods), callers (member names
	  are made unique over the kept members), `Reflect.hasField` with a constant name, and the
	  `#[derive(Debug)]` check of a class holding it.

	What
	- `digest(cls)`: the `shape` answer, the counts and a short MD5 digest of the class's member names.
	- `record(cls)`: records `shape` for the class, its superclasses and every interface any of them
	  implements, in the current read-log unit. Type parameters are skipped.

	How
	- The digest lists instance fields, static fields and whether a constructor exists, sorted, so a log
	  line stays short for large classes. Keys are the read log's class keys (`pack.Name`, `.Name` for a
	  top-level class).
**/
class ClassShape {
	/**
		Digests computed in this request, by module and class key, with the declaration's position.

		Member lists do not change once a request reaches the compiler, and every saved unit asks the
		`shape` of its class again, so a large program asked for the same digests thousands of times
		(haxe_rust-sz3l). Not `@:persistent`, so each request starts empty.

		Two declarations of one module can share a class key: an extern whose `@:native` name matches
		another class, or a constant type argument (`Tag<"foo">` makes a root-package class `Sfoo`). A
		remembered digest is used only for the declaration at the same position, so the read log still
		sees each declaration's own answer and still reports the conflict. Type parameters and constant
		type arguments are never remembered.
	**/
	static var digestByClass:Map<String, {digest:String, file:String, min:Int}> = [];

	public static function digest(classType:ClassType):String {
		if (classType.kind.match(KTypeParameter(_) | KExpr(_)))
			return computeDigest(classType);
		var cacheKey = classType.module + "|" + classType.pack.join(".") + "." + classType.name;
		var position = haxe.macro.Context.getPosInfos(classType.pos);
		var known = digestByClass.get(cacheKey);
		if (known != null && known.min == position.min && known.file == position.file)
			return known.digest;
		var computed = computeDigest(classType);
		if (known == null)
			digestByClass.set(cacheKey, {digest: computed, file: position.file, min: position.min});
		return computed;
	}

	static function computeDigest(classType:ClassType):String {
		var instance = [for (field in classType.fields.get()) field.name];
		var statics = [for (field in classType.statics.get()) field.name];
		instance.sort(Reflect.compare);
		statics.sort(Reflect.compare);
		var listed = instance.join(",") + "|" + statics.join(",") + "|" + (classType.constructor != null ? "new" : "");
		return instance.length + "+" + statics.length + (classType.constructor != null ? "+new " : " ")
			+ haxe.crypto.Md5.encode(listed).substr(0, 12);
	}

	public static inline function record(classType:ClassType):Void {
		if (FactReadLog.enabled)
			recordWithAncestors(classType, []);
	}

	/**
		Records `shape` of `classType` alone, for a scan that reads only the class's own metadata, fields,
		statics and constructor. Recording its ancestors too would rescan it whenever dead-code
		elimination changes an ancestor, although its result cannot change.
	**/
	public static inline function recordOwn(classType:ClassType):Void {
		if (FactReadLog.enabled && !classType.kind.match(KTypeParameter(_)))
			FactReadLog.record(Shape, classType.pack.join(".") + "." + classType.name, digest(classType));
	}

	static function recordWithAncestors(classType:ClassType, seen:Map<String, Bool>):Void {
		// A type parameter (`T` of `Box<T>`) is not a declaration: it has no members to lose.
		if (classType.kind.match(KTypeParameter(_)))
			return;
		var key = classType.pack.join(".") + "." + classType.name;
		if (seen.exists(key))
			return;
		seen.set(key, true);
		FactReadLog.record(Shape, key, digest(classType));
		if (classType.superClass != null)
			recordWithAncestors(classType.superClass.t.get(), seen);
		for (implemented in classType.interfaces)
			recordWithAncestors(implemented.t.get(), seen);
	}
}
#end
