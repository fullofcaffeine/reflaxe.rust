package reflaxe.rust.facts;

/**
	Names of the questions about the rest of the program that one class's generated Rust can depend on.

	Why
	- Incremental generation (haxe_rust-qpam) will reuse a class's saved Rust when Haxe did not re-type
	  the class. Re-typing covers the class's own code and the declarations it depends on, but not
	  facts that another module can change on its own: a new subclass elsewhere, a private field read
	  from another class, a field name used on a `Dynamic` anywhere. Those answers must be recorded.
	- One spelling per question keeps the read log, its tests and later cache checks in agreement.

	What
	- Each value is the text written in `facts_read_log.txt`. Keys and answers are plain strings, so the
	  log never holds a typed value.

	How
	- `FactReadLog.record` takes one of these names, the key the compiler already uses for the subject,
	  and the answer the compiler acted on.
**/
enum abstract FactQuery(String) to String {
	/** Key: class key (`pack.Name`). Answer: `1` when an emitted class extends it, else `0`. **/
	var ClassHasSubclass = "class-has-subclass";

	/** Key: `pack.Name#field`. Answer: `1` when the private member must be `pub(crate)`, else `0`. **/
	var CrateVisibleField = "crate-visible-field";

	/** Key: a run-time field name. Answer: `1` when the program reads or writes it on a `Dynamic`. **/
	var DynamicFieldName = "dynamic-field-name";

	/** Key: `*`. Answer: `1` when the program uses any field name on a `Dynamic`. **/
	var AnyDynamicFieldName = "any-dynamic-field-name";

	/**
		Key: the parent Rust module path (`a::b`). Answer: the sorted generated descendant module paths
		relative to it, joined by `,`. Asked only with `-D rust_nested_modules`.
	**/
	var ChildModules = "child-modules";

	/**
		Key: `pack.Name::field`. Answer: `1` when the `var` needs its own storage, which includes a
		subclass anywhere in the program touching the stored value, else `0`.
	**/
	var StoredField = "stored-field";

	/**
		Key: `pack.Name` (a top-level class prints as `Name`). Answer: `copy` or `clone` when value-struct
		inference accepted the class in this compilation, else `0`. Inference depends on how every module
		uses the class, so a use elsewhere can change it. Explicit `@:rustStruct` is the class's own
		declaration and is not asked.
	**/
	var StructKind = "struct-kind";

	/**
		Key: the caught class, `pack.Name`. Answer: the emitted concrete classes a typed `catch` of it must
		accept, as sorted class keys joined by `,`. A new subclass in any module changes it.
	**/
	var CatchSubtypes = "catch-subtypes";

	/**
		Key: a class key: the unit's class, each class whose member Rust names the unit resolves, and their
		superclasses and implemented interfaces. Answer: the counts and a digest of the member names the
		class still has after dead-code elimination. Removing the last use of a framework std method removes
		the field from a class Haxe does not type again, so its Rust changes without a re-type, and so can
		the Rust of subclasses (they repeat inherited methods) and of callers (member names are made unique
		over the kept members).
	**/
	var Shape = "shape";

	/**
		Key: a Haxe module label (`pack.Module`). Answer: `1` when the module is a metal island, so the
		print-time metal checks apply to it, else `0`. Asked while the unit's Rust is printed, in the portable
		profile only. Another module's metadata can make a module an island.
	**/
	var MetalIsland = "metal-island";

	/**
		Not a question: the generated file the unit writes (key `-`, answer the path relative to the crate
		root, for example `src/pack/name.rs`). Tools use it to map a changed file back to its unit.
	**/
	var OutputFile = "output-file";
}
