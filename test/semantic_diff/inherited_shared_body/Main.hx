interface Scoring {
	public function score(value:Int):Int;
}

class BaseScore implements Scoring {
	public function new() {}

	public function weight():Int {
		return 2;
	}

	static function normalize(value:Int):Int {
		return value < 0 ? -value : value;
	}

	public function score(value:Int):Int {
		final points = normalize(value);
		final scaled = points * weight();
		return scaled + 17;
	}
}

class LegacyScore extends BaseScore {}

class WeightedScore extends BaseScore {
	override public function weight():Int {
		return 5;
	}
}

class Main {
	static function throughBase(base:BaseScore):Void {
		Sys.println(base.score(-3));
	}

	static function throughInterface(scorer:Scoring):Void {
		Sys.println(scorer.score(-3));
	}

	static function main() {
		final legacy = new LegacyScore();
		Sys.println(legacy.score(-3));
		throughBase(legacy);
		throughInterface(legacy);

		final weighted = new WeightedScore();
		Sys.println(weighted.score(-3));
		throughBase(weighted);
		throughInterface(weighted);
	}
}
