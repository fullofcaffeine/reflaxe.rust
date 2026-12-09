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
		Not a question: the generated file the unit writes (key `-`, answer the path relative to the crate
		root, for example `src/pack/name.rs`). Tools use it to map a changed file back to its unit.
	**/
	var OutputFile = "output-file";
}
