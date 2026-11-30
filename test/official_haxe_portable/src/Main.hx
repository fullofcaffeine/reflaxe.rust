class Main {
  static function main():Void {
    final common = new unit.TestNull();

    QualificationSpec.run();

    final issue = new unit.issues.Issue6299();
    issue.test();

    if (common == null)
      Sys.exit(105);
    #if official_haxe_inject_failure
    QualificationAssert.truth(false, 106);
    #end
    Sys.println("official-haxe-portable: 3 scopes passed");
  }
}
