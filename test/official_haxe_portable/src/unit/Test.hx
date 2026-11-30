package unit;

/**
 * Why: The official Haxe unit classes inherit from a utest-based helper that would pull the whole
 * upstream runner into this bounded qualification lane.
 *
 * What: Supplies only the assertion operations used by the two pinned ordinary test classes.
 *
 * How: A failed assertion exits with a stable nonzero status. The official test sources remain
 * byte-for-byte unchanged. They resolve this class through the adapter's earlier class path.
 */
class Test {
  public function new() {}

  function t(value:Bool):Void {
    if (!value)
      Sys.exit(103);
  }

  function f(value:Bool):Void {
    if (value)
      Sys.exit(104);
  }
}
