/** Text such as @:rustTest in documentation must not make this dormant module a root. */
class UnlinkedRustTests {
	static final example = "@:rustTest";
	static final regexExample = ~/[\/]@:rustTest/;
	static var impossible:MissingDormantType;
}
