/**
 * Why: compound shifts must preserve Haxe evaluation order while masking counts.
 * What: each array receiver/index is evaluated once, before the mutating RHS.
 * How: start with -1, replace storage with 8 in the RHS, and shift the saved
 * value by 63 (equivalent to 31); check both the result and stored value.
 */
class Main {
    static var values:Array<Int> = [-1];
    static var events:Array<String> = [];
    static function receiver():Array<Int> { events.push("receiver"); return values; }
    static function index():Int { events.push("index"); return 0; }
    static function count():Int { events.push("rhs"); values[0] = 8; return 63; }
    static function require(result:Int, expected:Int):Void {
        if (result != expected || values[0] != expected || events.join(":") != "receiver:index:rhs")
            throw "compound shift value or evaluation order changed";
    }
    static function main() {
        values = [-1]; events = [];
        var left:Int = (receiver()[index()] <<= count());
        require(left, -2147483647 - 1);
        Sys.println("left," + left + "," + values[0] + "," + events.join(":"));
        values = [-1]; events = [];
        var right:Int = (receiver()[index()] >>= count());
        require(right, -1);
        Sys.println("right," + right + "," + values[0] + "," + events.join(":"));
        values = [-1]; events = [];
        var logical:Int = (receiver()[index()] >>>= count());
        require(logical, 1);
        Sys.println("logical," + logical + "," + values[0] + "," + events.join(":"));
    }
}
