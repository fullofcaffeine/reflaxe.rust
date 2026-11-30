/**
 * Why: logical compound shifts share a value rule across different storage owners.
 * What: require the old value, a masked count, one receiver/RHS evaluation, and
 * the same assigned and returned result for fields, properties, and records.
 * How: each RHS replaces -1 with 8 and returns 63. The saved -1 logically shifted
 * by 31 must produce 1; a late read or unmasked count produces another outcome.
 */
class Main {
    static var stored:Int = -1;
    static var events:String = "";
    static function check(label:String, result:Int, value:Int, expectedEvents:String):Void {
        if (result != 1 || value != 1 || events != expectedEvents)
            throw label + ": result=" + result + ", value=" + value + ", events=" + events;
        Sys.println(label + ":1:" + events);
    }
    static function staticRhs():Int { events += "rhs;"; stored = 8; return 63; }
    static function main():Void {
        events = "";
        var result = (stored >>>= staticRhs());
        check("static", result, stored, "rhs;");
        {
            var box = new Box();
            events = "";
            function receiver():Box { events += "receiver;"; return box; }
            function rhs():Int { events += "rhs;"; box.value = 8; return 63; }
            var result = (receiver().value >>>= rhs());
            check("instance", result, box.value, "receiver;rhs;");
        }
        {
            var record:{value:Int} = {value: -1};
            events = "";
            function receiver():{value:Int} { events += "receiver;"; return record; }
            function rhs():Int { events += "rhs;"; record.value = 8; return 63; }
            var result = (receiver().value >>>= rhs());
            check("record", result, record.value, "receiver;rhs;");
        }
        {
            var box = new PropertyBox();
            events = "";
            function receiver():PropertyBox { events += "receiver;"; return box; }
            function rhs():Int { events += "rhs;"; box.stored = 8; return 63; }
            var result = (receiver().value >>>= rhs());
            check("property", result, box.stored, "receiver;rhs;");
            if (box.reads != 1 || box.writes != 1) throw "property access count changed";
        }
        {
            var value:UInt = 0xffffffff;
            var count = 63;
            var result = (value >>= count);
            events = "";
            check("uint-local", result, value, "");
        }
    }
}
private class Box {
    public var value:Int = -1;
    public function new() {}
}
private class PropertyBox {
    public var stored:Int = -1;
    public var reads:Int = 0;
    public var writes:Int = 0;
    public var value(get,set):Int;
    public function new() {}
    function get_value():Int { reads++; return stored; }
    function set_value(value:Int):Int { writes++; return stored = value; }
}
