# Lint guard maintenance

Dynamic-use exceptions belong beside the exact source line as a trailing
`// dynamic-usage-guard: allow REASON` comment with a non-empty reason.
Do not restore RustCompiler line-number approvals: inserting unrelated source
must not move an approval to another operation. Keep legacy exceptions scoped
until they are explicitly migrated and reviewed.

The Dynamic guard is lexical evidence, not a Haxe semantic proof. Changes to
its scanner must exercise the real shell script with both ripgrep and the
fallback path, including fake annotations inside strings, interpolation,
regular expressions, and block comments. An annotation applies only to its
own physical line.
