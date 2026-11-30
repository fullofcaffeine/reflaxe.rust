import haxe.ds.StringMap;

/**
 * Why: a generic nullable result uses Option<T> in Rust, even when String
 * carries null internally after the caller applies the type parameter.
 * What: exercise a user-defined generic return alongside the standard map.
 * How: the same value is returned or omitted without a platform dependency.
 */
private class Slot<T> {
	final value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function read(present:Bool):Null<T> {
		return present ? value : null;
	}
}

class Main {
	/**
	 * Why: Std.string on a known String can be specialized before boxing.
	 * What: require the real Dynamic parameter conversion at each call site.
	 * How: contain Dynamic at this test boundary and return concrete text
	 * through the standard API whose contract is being exercised.
	 */
	static function dynamicText(value:Dynamic):String { // dynamic-usage-guard: allow Exercise generic nullable String conversion at an actual Dynamic parameter.
		return Std.string(value);
	}

	/**
	 * Why: a boxed null-string payload can print "null" while testing non-null.
	 * What: preserve Haxe null equality across the actual Dynamic boundary.
	 * How: compare inside a Dynamic-typed parameter, before string formatting.
	 */
	static function expectDynamicNull(label:String, value:Dynamic):Void { // dynamic-usage-guard: allow Test null identity before Dynamic string formatting can hide a boxed null.
		if (value != null)
			throw label + ": expected Dynamic null"; // dynamic-usage-guard: allow Diagnostic names the Dynamic null identity contract under test.
		Sys.println(label + "=null");
	}

	/** Checks that text, including the literal "null", stays non-null at this boundary. */
	static function expectDynamicString(label:String, value:Dynamic, expected:String):Void { // dynamic-usage-guard: allow Verify present String payloads remain non-null across Dynamic conversion.
		if (value == null || Std.string(value) != expected)
			throw label + ": expected non-null String contents";
		Sys.println(label + "=" + expected);
	}

	static function expect(label:String, actual:String, expected:String):Void {
		if (actual != expected)
			throw label + ": expected " + expected + ", got " + actual;
		Sys.println(label + "=" + actual);
	}

	/**
	 * Why: local object literals can be flattened into scalar variables.
	 * What: require actual typed record storage across a function boundary.
	 * How: keep this function non-inline and read and write its record parameter.
	 */
	static function checkTypedRecord(record:{value:String}, nullString:String):Void {
		// A typed record must retain its String carrier for typed reads, while
		// the same field value passed to Dynamic must preserve null equality.
		if (record.value != null)
			throw "typed record must preserve initial String null";
		record.value = "stored-value";
		expectDynamicString("record-present", record.value, "stored-value");
		record.value = nullString;
		if (record.value != null)
			throw "typed record must preserve assigned String null";
		expectDynamicNull("record-null", record.value);

	}

	/** Exercises a Dynamic-declared field in runtime record storage, without local flattening. */
	static function checkDynamicRecord(record:{value:Dynamic}):Void { // dynamic-usage-guard: allow Require Dynamic-declared record storage instead of a scalarized local value.
		expectDynamicNull("dynamic-record-null", record.value);
	}

	static function main():Void {
		var map = new StringMap<String>();
		map.set("present", "map-value");
		var present:String = map.get("present");
		var missing:String = map.get("missing");
		expect("map-typed", present, "map-value");
		expect("map-missing", missing == null ? "null" : missing, "null");
		// The helper's Dynamic parameter must receive the
		// string payload or null, never the enclosing Rust Option value.
		expect("map-boxed", dynamicText(map.get("present")), "map-value");
		expect("map-boxed-missing", dynamicText(map.get("missing")), "null");

		var slot = new Slot<String>("slot-value");
		var slotPresent:String = slot.read(true);
		var slotMissing:String = slot.read(false);
		expect("slot-typed", slotPresent, "slot-value");
		expect("slot-missing", slotMissing == null ? "null" : slotMissing, "null");
		expect("slot-boxed", dynamicText(slot.read(true)), "slot-value");
		expect("slot-boxed-missing", dynamicText(slot.read(false)), "null");

		// Array.pop is an extern instance method, so it exercises the other
		// existing call path that consumes the generic return conversion.
		var values = ["array-value"];
		var popped:String = values.pop();
		var empty:String = values.pop();
		expect("array-typed", popped, "array-value");
		expect("array-missing", empty == null ? "null" : empty, "null");
		var boxedValues = ["array-boxed-value"];
		expect("array-boxed", dynamicText(boxedValues.pop()), "array-boxed-value");
		expect("array-boxed-missing", dynamicText(boxedValues.pop()), "null");
		expectDynamicNull("map-null-equality", map.get("missing"));
		expectDynamicNull("slot-null-equality", slot.read(false));
		expectDynamicNull("array-null-equality", boxedValues.pop());
		map.set("stored-null", null);
		expectDynamicNull("map-present-null", map.get("stored-null"));

		var nullString:String = null;
		expectDynamicNull("direct-null", nullString);
		expectDynamicString("direct-present", "value", "value");
		expectDynamicString("literal-null", "null", "null");

		checkTypedRecord({value: nullString}, nullString);
		checkDynamicRecord({value: nullString});
	}
}
