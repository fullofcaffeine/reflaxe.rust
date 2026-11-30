/**
 * Why: a block used as a return value must preserve reusable closure captures.
 * What: cover shared class, record, and array returns plus an ordinary final local.
 * How: invoke closures twice and observe identity, mutations, and side effects.
 */
class Main {
    static function finalLocal():Box {
        var value = new Box();
        return value;
    }
    static function main():Void {
        var box = new Box();
        var calls = 0;
        function blockValue():Box { return { calls++; box; }; }
        var expressionValue = () -> box;
        var first = blockValue();
        first.value = 7;
        if (blockValue() != box || calls != 2 || box.value != 7) throw "block return changed identity or effects";
        if (expressionValue() != box || expressionValue() != box) throw "expression return changed identity";
        var record:{value:Int} = {value: 1};
        function recordBlock():{value:Int} { return { calls++; record; }; }
        recordBlock().value = 9;
        if (recordBlock().value != 9 || record.value != 9 || calls != 4) throw "record block return changed sharing";
        var values = [1];
        function arrayBlock():Array<Int> { return { calls++; values; }; }
        arrayBlock()[0] = 11;
        if (arrayBlock()[0] != 11 || values[0] != 11 || calls != 6) throw "array block return changed sharing";
        if (finalLocal().value != 1) throw "ordinary return changed value";
        Sys.println("closure-block-returns-ok");
    }
}
private class Box {
    public var value:Int = 1;
    public function new() {}
}
