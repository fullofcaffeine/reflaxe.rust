import reflaxe.rust.ast.RustAST.RustExpr;
import reflaxe.rust.ast.RustAST.RustPath;
import reflaxe.rust.ast.RustASTPrinter;

/**
 * Why: arithmetic inside bitwise expressions must be readable without memorizing
 * Rust's precedence table, while retaining the exact grouping from the AST.
 * What: independently specified output examples, including nested operands.
 * How: compare the structural printer's output with explicit Rust expressions.
 */
class RustBinaryPrecedenceContract {
	static final rust = new StringBuf();

	static function check(expr:RustExpr, expected:String, value:Int):Void {
		var actual = RustASTPrinter.printExprForInjection(expr);
		if (actual != expected)
			throw 'Expected `$expected`, got `$actual`';
		rust.add('    assert_eq!($actual, $value);\n');
	}

	static function main():Void {
		var a = EPath(RustPath.single("a"));
		var b = EPath(RustPath.single("b"));
		var c = EPath(RustPath.single("c"));
		check(EBinary("&", EBinary("+", a, b), c), "(a + b) & c", 2);
		check(EBinary("^", EBinary("*", a, b), c), "(a * b) ^ c", 62);
		check(EBinary("|", a, EBinary("-", b, c)), "a | (b - c)", 21);
		check(EBinary("<<", a, EBinary("+", b, c)), "a << (b + c)", 640);
		check(EBinary(">>", EBinary("/", a, b), c), "(a / b) >> c", 1);
		check(EBinary("&", a, EBinary("%", b, c)), "a & (b % c)", 0);
		check(EBinary("+", a, EBinary("*", b, c)), "a + b * c", 26);
		check(EBinary("-", a, EBinary("-", b, c)), "a - (b - c)", 19);
		check(EBinary("*", EBinary("+", a, b), c), "(a + b) * c", 46);
		check(EBinary("&", a, EBinary("&", b, c)), "a & (b & c)", 0);
		Sys.print("fn main() {\n    let (a, b, c) = (20i32, 3i32, 2i32);\n" + rust.toString() + "}\n");
	}
}
