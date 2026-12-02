/** A precise extern checks that native mutation reaches the original captured cell. */
@:native("std::mem")
extern class NativeMemory {
    @:native("swap")
    static function swapInt(left:rust.MutRef<Int>, right:rust.MutRef<Int>):Void;
}

class Main {
    static function main() {
        var value = 1;
        function reset():Void { value = 4; }
        reset();
        var other = 9;
        NativeMemory.swapInt(value, other);
        if (value != 9 || other != 4) throw "native borrow changed the wrong storage";
        Sys.println(value + "," + other);
        reset();
        if (value != 4) throw "captured identity was lost";
    }
}
