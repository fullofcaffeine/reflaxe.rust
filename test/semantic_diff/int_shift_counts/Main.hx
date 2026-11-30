/** Independent reference probe for 32-bit shift result bits. */
class Main {
    static function emit(kind:String, value:Int, count:Int, result:Int) {
        Sys.println(kind + "," + value + "," + count + "," + result);
    }
    static function require(actual:Int, expected:Int):Void {
        if (actual != expected) throw "shift contract: " + actual + " != " + expected;
    }
    static function main() {
        // Independent boundary expectations, in addition to interpreter comparison.
        var negative = -1;
        var width = 32;
        var unsigned:UInt = negative;
        require(negative >>> width, -1);
        require(negative >>> (width - 1), 1);
        require(negative >> (width - 1), -1);
        require(unsigned >> 1, 2147483647);
        require(1 << width, 1);
        require(1 << -1, -2147483647 - 1);
        var values:Array<Int> = [-2147483647 - 1, -65537, -1, 0, 1, 65537, 2147483647];
        var counts:Array<Int> = [-33, -32, -1, 0, 1, 3, 8, 16, 24, 31, 32, 33, 63, 64];
        for (value in values) {
            var unsigned:UInt = value;
            for (count in counts) {
                emit("int-left", value, count, value << count);
                emit("int-right", value, count, value >> count);
                emit("int-logical", value, count, value >>> count);
                emit("uint-left", value, count, unsigned << count);
                emit("uint-right", value, count, unsigned >> count);
                emit("uint-logical", value, count, unsigned >>> count);
            }
        }
    }
}
