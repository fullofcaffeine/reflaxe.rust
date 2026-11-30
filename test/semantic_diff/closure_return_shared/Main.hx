/**
 * Why: reusable closures must not consume shared values captured from their owner.
 * What: two calls return the same class, record, or array identity.
 * How: mutate through the first returned alias, then observe through the second.
 */
class Main {
    static function main():Void {
        var box = new Box();
        function classValue():Box { return box; }
        var first = classValue();
        first.value = 7;
        var second = classValue();
        if (first != second || second.value != 7 || box.value != 7) throw "class return lost shared identity";
        var record:{value:Int} = {value: 1};
        function recordValue():{value:Int} { return record; }
        var firstRecord = recordValue();
        firstRecord.value = 9;
        if (recordValue().value != 9 || record.value != 9) throw "record return lost shared identity";
        var values = [1];
        function arrayValue():Array<Int> { return values; }
        var firstArray = arrayValue();
        firstArray[0] = 11;
        if (arrayValue()[0] != 11 || values[0] != 11) throw "array return lost shared identity";
        Sys.println("closure-shared-returns-ok");
    }
}
private class Box {
    public var value:Int = 1;
    public function new() {}
}
