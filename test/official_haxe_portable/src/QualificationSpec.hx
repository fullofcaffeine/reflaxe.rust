import haxe.macro.Context;
import haxe.macro.Expr;
import sys.io.File;

/**
 * Why: Official `*.unit.hx` files are expression specifications expanded by the upstream all-suite
 * runner. Compiling that runner would silently broaden this smoke to more than one thousand files.
 *
 * What: Expands the one manifest-selected specification file into runtime truth assertions.
 *
 * How: The CI owner passes the already digest-verified file through `official_haxe_unitstd`. The
 * adapter keeps top-level variable declarations and wraps each remaining Boolean expression in a
 * runtime assertion. Normal Haxe typing rejects an unsupported shape. Generated positions point to
 * the unchanged upstream file.
 */
class QualificationSpec {
  public static macro function run():Expr {
    final path = Context.definedValue("official_haxe_unitstd");
    if (path == null || path.length == 0)
      Context.fatalError("official_haxe_unitstd must name the reviewed upstream specification", Context.currentPos());
    final source = File.getContent(path);
    final position = Context.makePosition({file: path, min: 0, max: source.length});
    final parsed = Context.parseInlineString('{$source\n}', position);
    final expressions = switch parsed.expr {
      case EBlock(values): values;
      case _: Context.fatalError("official unitstd specification must parse as a block", position);
    };
    return macro $b{[
      for (index => expression in expressions)
        switch expression.expr {
          case EVars(_): expression;
          case _: macro @:pos(expression.pos) QualificationAssert.truth($expression, $v{10 + index});
        }
    ]};
  }
}
