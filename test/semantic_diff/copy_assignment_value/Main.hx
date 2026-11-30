/**
 * Why: Haxe assignment expressions return their assigned value; Rust assignments return unit.
 * What: protect primitive local assignments used by callers, chained assignments,
 * and return expressions, including the form emitted by inline abstracts.
 * How: independent constants check both returned values and final storage.
 */
class Main {
    static function twice(value:Int):Int { return value * 2; }
    static function returned():Int {
        var value = 0;
        return value = 17;
    }
    static function main():Void {
        var first = 0;
        var second = 0;
        var result = (first = second = 7);
        if (first != 7 || second != 7 || result != 7) throw "chained assignment value changed";
        var argument = twice(first = 9);
        if (argument != 18 || first != 9) throw "argument assignment value changed";
        var flag = false;
        var assignedFlag = (flag = true);
        if (!flag || !assignedFlag) throw "boolean assignment value changed";
        var decimal = 0.0;
        var assignedDecimal = (decimal = 2.5);
        if (decimal != 2.5 || assignedDecimal != 2.5) throw "float assignment value changed";
        if (returned() != 17) throw "returned assignment value changed";
        Sys.println("copy-assignment-values-ok");
    }
}
