/**
 * Why: numeric compound assignment reads the old captured value before its RHS.
 * What: protect arithmetic behavior when a closure mutates that same storage.
 * How: fixed independent expectations distinguish the saved value from the
 * replacement written by each RHS, and check exactly one call and stored result.
 */
class Main {
    static function main() {
        {
            var value = 10;
            var calls = 0;
            function rhs():Int { calls++; value = 100; return 2; }
            var result = (value += rhs());
            if (result != 12 || value != 12 || calls != 1) throw "captured addition changed";
            Sys.println("add=" + result);
        }
        {
            var value = 10;
            var calls = 0;
            function rhs():Int { calls++; value = 100; return 2; }
            var result = (value *= rhs());
            if (result != 20 || value != 20 || calls != 1) throw "captured multiplication changed";
            Sys.println("multiply=" + result);
        }
        {
            var value = 5.5;
            var calls = 0;
            function rhs():Float { calls++; value = 100.0; return 2.25; }
            var result = (value -= rhs());
            if (result != 3.25 || value != 3.25 || calls != 1) throw "captured float subtraction changed";
            Sys.println("subtract=" + result);
        }
    }
}
