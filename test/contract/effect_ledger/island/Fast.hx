/**
	`@:rustMetal` makes this whole module a metal island, so the print-time metal checks also apply to
	`FastMode`, which has no metadata of its own: its `metal-island` answer is set by `FastToken`.
**/
@:rustMetal
enum FastToken {
	Zero;
	One;
}

enum FastMode {
	On;
	Off;
}
