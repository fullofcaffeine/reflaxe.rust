class EnumProbe {
	static final selected = FeatureState;

	public function new() {}

	function check():Bool {
		return selected.Enabled == Enabled;
	}
}

private enum FeatureState {
	Disabled;
	Enabled;
}
