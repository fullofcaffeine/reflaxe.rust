class EnumProbe {
	static final selected = FeatureState;
	static var dynamicSelected:Dynamic = FeatureState;

	public function new() {}

	function check():Bool {
		dynamicSelected = "dynamic";
		return selected.Enabled == Enabled && dynamicSelected == "dynamic";
	}

	function untouched():Bool {
		return false;
	}
}

private enum FeatureState {
	Disabled;
	Enabled;
}
