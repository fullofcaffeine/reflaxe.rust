package factslog.color;

import factslog.Color;

class Mixer {
	public static function mix(color:Color):Int {
		return switch (color) {
			case Red: 1;
			case Green: 2;
		}
	}
}
