/** Narrow runtime assertion used by the pinned official `unitstd` specification adapter. */
class QualificationAssert {
  public static function truth(value:Bool, code:Int):Void {
    if (!value) {
      Sys.exit(code);
    }
  }
}
