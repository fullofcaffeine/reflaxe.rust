/**
 * This module must remain untyped. Metadata text in comments and strings is not a test root.
 * Example only: @:rustTest
 */
class DormantMetadataText {
	static final example = "@:rustTest";
	static final regexExample = ~/[\/]@:rustTest/;
	static final invalid:MissingDormantType = null;
}
