/**
 * Why: reusable closures retain lexical this and outer values across nested calls.
 * What: direct and nested callbacks return the same shared object on every call.
 * How: mutate one returned alias and check identity and state through sibling calls.
 */
class Main {
    static function main():Void {
        var box = new Box();
        var self = box.selfCallback();
        var first = self();
        first.value = 7;
        if (self() != box || self().value != 7) throw "captured this lost identity";

        var nestedSelf = box.nestedSelfCallback();
        var leftSelf = nestedSelf();
        var rightSelf = nestedSelf();
        leftSelf().value = 11;
        if (rightSelf() != box || rightSelf().value != 11 || leftSelf() != rightSelf())
            throw "nested this lost identity";

        var make = () -> () -> box;
        var left = make();
        var right = make();
        left().value = 13;
        if (left() != box || right() != box || right().value != 13 || make()().value != 13)
            throw "nested local capture lost identity";
        Sys.println("closure-this-nested-returns-ok");
    }
}

/** A shared receiver whose callbacks retain its lexical identity. */
private class Box {
    public var value:Int = 1;
    public function new() {}
    public function selfCallback():() -> Box {
        return () -> this;
    }
    public function nestedSelfCallback():() -> (() -> Box) {
        return () -> () -> this;
    }
}
