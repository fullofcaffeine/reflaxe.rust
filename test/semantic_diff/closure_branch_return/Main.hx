/**
 * Why: each return path must retain shared values captured by a reusable closure.
 * What: cover switch arms and try/catch values without adding source workarounds.
 * How: call each path twice, then check identity and mutations through the owner.
 */
class Main {
    static function main():Void {
        var box = new Box();
        var other = new Box();
        function selected(choice:Int):Box {
            return switch choice { case 0: box; case 1: other; default: box; };
        }
        function attempted(fail:Bool):Box {
            return try { if (fail) throw "expected"; box; } catch (_:String) box;
        }
        selected(0).value = 7;
        if (selected(2) != box || selected(0).value != 7) throw "switch return changed sharing";
        if (selected(1) != other || selected(1).value != 1) throw "switch alternate changed sharing";
        attempted(false).value = 9;
        if (attempted(true) != box || attempted(false).value != 9 || box.value != 9) throw "try return changed sharing";
        Sys.println("closure-branch-returns-ok");
    }
}
private class Box {
    public var value:Int = 1;
    public function new() {}
}
