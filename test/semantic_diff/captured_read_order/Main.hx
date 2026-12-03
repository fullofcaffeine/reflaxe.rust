/** Every RHS mutates its captured LHS; evaluation must keep the old value once. */
class Main {
    static function pair(first:Int, second:Int):Int { return first * 10 + second; }

    static function integerAdd():Void {
        var value = 6;
        var calls = 0;
        function rhs():Int { calls++; value = 10; return 3; }
        var result = value + rhs();
        if (result != 9 || value != 10 || calls != 1) throw "integer read order";
        Sys.println("int:" + result + ":" + value + ":" + calls);
    }

    static function floatingAdd():Void {
        var value:Float = 1.5;
        var calls = 0;
        function rhs():Float { calls++; value = 10.5; return 0.5; }
        var result = value + rhs();
        if (result != 2.0 || value != 10.5 || calls != 1) throw "float read order";
        Sys.println("float:" + (result == 2.0) + ":" + (value == 10.5) + ":" + calls);
    }

    static function nullableAdd():Void {
        var value:Null<Int> = 7;
        var calls = 0;
        function rhs():Int { calls++; value = 11; return 2; }
        var result = value + rhs();
        if (result != 9 || value != 11 || calls != 1) throw "nullable read order";
        Sys.println("nullable:" + result + ":" + value + ":" + calls);
    }

    static function equality():Void {
        var value = 4;
        var calls = 0;
        function rhs():Int { calls++; value = 9; return 4; }
        var result = value == rhs();
        if (!result || value != 9 || calls != 1) throw "comparison read order";
        Sys.println("equal:" + result + ":" + value + ":" + calls);
    }

    static function argumentOrder():Void {
        var value = 5;
        var calls = 0;
        function rhs():Int { calls++; value = 9; return 2; }
        var result = pair(value, rhs());
        if (result != 52 || value != 9 || calls != 1) throw "argument read order";
        Sys.println("args:" + result + ":" + value + ":" + calls);
    }

    static function nestedRead():Void {
        var value = 5;
        var calls = 0;
        function rhs():Int { calls++; value = 9; return 2; }
        var result = (value + 1) + rhs();
        if (result != 8 || value != 9 || calls != 1) throw "nested read order";
        Sys.println("nested:" + result + ":" + value + ":" + calls);
    }

    static function shortCircuit():Void {
        var value = false;
        var calls = 0;
        function rhs():Bool { calls++; value = true; return true; }
        var skipped = value && rhs();
        if (skipped || value || calls != 0) throw "short circuit became eager";
        var evaluated = value || rhs();
        if (!evaluated || !value || calls != 1) throw "short circuit read order";
        Sys.println("lazy:" + skipped + ":" + evaluated + ":" + calls);
    }

    static function main():Void {
        integerAdd();
        floatingAdd();
        nullableAdd();
        equality();
        argumentOrder();
        nestedRead();
        shortCircuit();
    }
}
