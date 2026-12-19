class Main {
	static function main() {
		var child = new GenericChild();
		Sys.println(child.differs(1, 2));
		Sys.println(child.differs("same", "same"));
		Sys.println(child.identity("plain"));
		Sys.println(child.decoratedLabel());
		Sys.println(child.childComparison(4, 4));
		var base:GenericBase = child;
		Sys.println(base.label());
	}
}
