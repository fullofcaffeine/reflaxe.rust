package rust.tui;

/**
	Layout direction for `UiNode.Layout`.

	Why
	- Most TUIs are built by splitting the screen into rows/columns with constraints.

	What
	- Horizontal: split into columns (left/right).
	- Vertical: split into rows (top/bottom).

	How
	- `UiNode.Layout(Vertical, [...], [...])` is typically used for header/body/footer.
	- `@:keep`: the native helper `rust/tui/native/tui_demo.rs` imports this enum directly, and Haxe's
	  dead-code elimination cannot see that Rust reference, so the enum stays whenever its module loads.
**/
@:keep
enum LayoutDir {
	Horizontal;
	Vertical;
}

