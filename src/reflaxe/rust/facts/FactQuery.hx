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

	/** Key: class key (`pack.Name`). Answer: `1` when the program converts a `Dynamic` value to that class or interface, a typed `catch` included. **/
	var ObjectTarget = "object-target";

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
		Key: `pack.Name` of an enum. Answer: `1` when a value of the bare enum type receives `null` somewhere
		in the program, so the enum has a null variant (`EnumNullPolicy`), else `0`.
	**/
	var EnumHoldsNull = "enum-holds-null";

	/**
		Key: `pack.Name` of a library class. Answer: `1` when the program contains the class, else `0`. A catch of
		`haxe.Exception` makes a `haxe.ValueException` only in a program that uses that class somewhere.
	**/
	var KeptClass = "kept-class";

	/**
		Key: a class key: the unit's class, each class whose member Rust names the unit resolves or whose
		member list it reads (a constant `Reflect.hasField`/`setField`, a `toString` lookup, the
		`#[derive(Debug)]` check of a field's class), and their superclasses and implemented interfaces. Answer: the counts and a digest of the member names the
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
		Key: `pack.Name.method/arity`, a class that owns a generated trait method. Answer: the generic
		parameters of each overriding method in an emitted subclass, printed and joined by `;`. The trait's
		Rust merges their bounds, so editing or adding an override elsewhere changes it. Interface traits
		take no method generics, so interfaces never ask it.
	**/
	var OverriderBounds = "overrider-bounds";

	/**
		Key: `pack.Name.method/arity`, a class whose generated trait declares the method. Answer: the positions of
		the parameters for which a subclass declares another default value, joined by `,`. For these the trait has
		a function that gives the default of the object's own class (`emitDefaultFunctions`).
	**/
	var OverriddenDefaults = "overridden-defaults";

	/**
		Key: a type parameter (`GenericNeedAnalyzer.parameterKey`), or `*`. Answer: the Rust bounds the
		parameter needs because a value of an open type is converted to Dynamic, as `owner=flags`, or an
		empty string. A call elsewhere can add a need to a class or method, and with it a bound in its
		Rust. `*` answers `1` when the crate has an `hx_box` module, which only the main unit declares.
	**/
	var GenericParameterNeeds = "generic-needs"; // dynamic-usage-guard: allow doc text above names the Haxe Dynamic type

	/**
		Key: `*`. Answer: `1` when the program has a `@:rustStruct` or an inferred value struct, else `0`.
		Lowering rewrites struct field holders in every block only then.
	**/
	var ProgramHasStructs = "program-has-structs";

	/**
		Key: a `@:rustStruct` class, `pack.Name`. Answer: its instance methods that change the receiver,
		sorted and joined by `,`. A caller's Rust depends on it (`&mut self`, a mutable place), and it can
		change when a nested field's class becomes an inferred value struct because of a use elsewhere.
	**/
	var StructMutating = "struct-mutating";

	/**
		Key: `*`. Answer: what the value-struct body walk of every class reads besides the class itself, as
		counts and a digest: the explicit `@:rustStruct` classes, the inference candidates, the set the walks
		treat as structs and the candidates still open when they start, the last two with `copy` or `clone`
		(step 9b-3). Only `structs:` units ask it; a use in any module that changes these sets changes it.
	**/
	var StructInferenceInput = "struct-inference-input";

	/**
		Key: a Haxe module path (`pack.Module`). Answer: a digest of the saved Dynamic crossings and owned
		local arrays whose source is in that module, or `0` when there are none. Asked when lowering looks
		up one, found or not, for the module of the looked-up position and of the saved action. The
		analysis that saves them runs over the whole program before lowering. No edit is known that changes
		them without re-typing the module or changing another logged answer; the question guards a changed
		choice, a miss that becomes a hit, and future analysis inputs.
	**/
	var RepresentationDigest = "representation-digest";

	/**
		Not a question: the generated file the unit writes (key `-`, answer the path relative to the crate
		root, for example `src/pack/name.rs`). Tools use it to map a changed file back to its unit.
	**/
	var OutputFile = "output-file";
}
