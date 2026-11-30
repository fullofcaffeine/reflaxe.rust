/**
 * Why: a shift RHS may mutate the captured local being assigned.
 * What: preserve the pre-RHS value and return the newly stored result.
 * How: each closure writes 8 and returns 63; the shift must still use -1,
 * and the closure must run exactly once. Counts are masked to five bits.
 */
class Main {
    static function main() {
        {
            var value = -1;
            var calls = 0;
            function rhs():Int { calls++; value = 8; return 63; }
            var result = (value <<= rhs());
            if (result != (-2147483647 - 1) || value != result || calls != 1)
                throw "captured left shift contract changed";
            Sys.println("left," + result + "," + value + "," + calls);
        }
        {
            var value = -1;
            var calls = 0;
            function rhs():Int { calls++; value = 8; return 63; }
            var result = (value >>= rhs());
            if (result != (-1) || value != result || calls != 1)
                throw "captured right shift contract changed";
            Sys.println("right," + result + "," + value + "," + calls);
        }
        {
            var value = -1;
            var calls = 0;
            function rhs():Int { calls++; value = 8; return 63; }
            var result = (value >>>= rhs());
            if (result != (1) || value != result || calls != 1)
                throw "captured logical shift contract changed";
            Sys.println("logical," + result + "," + value + "," + calls);
        }
    }
}
