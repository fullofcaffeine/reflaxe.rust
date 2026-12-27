#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/reflaxe-rust-diagnostics.XXXXXX")"

cleanup() {
  rm -rf "$tmp_root"
}
trap cleanup EXIT

haxe_bin="${HAXE_BIN:-}"
if [[ -z "$haxe_bin" ]]; then
  if [[ -x "$root_dir/node_modules/.bin/haxe" ]]; then
    haxe_bin="$root_dir/node_modules/.bin/haxe"
  else
    haxe_bin="haxe"
  fi
fi

# Runs a command in its own process group and kills the group after a number of seconds (exit 124), so a
# compile that hangs fails the check instead of the job (haxe_rust-iuze).
run_with_time_limit() {
  local seconds="$1"
  shift
  perl -e '
    my $seconds = shift @ARGV;
    my $pid = fork() // die "fork: $!";
    if ($pid == 0) { setpgrp(0, 0); exec { $ARGV[0] } @ARGV or exit 127; }
    local $SIG{ALRM} = sub { kill "KILL", -$pid; waitpid($pid, 0); exit 124; };
    # The child has its own process group, so pass on an interrupt of the check.
    $SIG{INT} = $SIG{TERM} = sub { kill "KILL", -$pid; waitpid($pid, 0); exit 130; };
    alarm $seconds;
    waitpid($pid, 0);
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
  ' "$seconds" "$@"
}

run_error_case() {
  local fixture="$1"
  local hxml="$2"
  local id="$3"
  local trigger="$4"
  local label="$5"
  local log="$tmp_root/${label}.log"
  local out="$tmp_root/${label}-out"
  set +e
  (cd "$root_dir/$fixture" && run_with_time_limit 300 "$haxe_bin" "$hxml" -D rust_codegen_only -D "rust_output=$out") >"$log" 2>&1
  local status=$?
  set -e
  if [[ "$status" -eq 124 ]]; then
    echo "error: $label did not finish within 300 seconds" >&2
    exit 1
  fi
  if [[ "$status" -eq 0 ]]; then
    echo "error: expected diagnostic error for $label" >&2
    exit 1
  fi
  grep -Fq "[$id]" "$log" || { echo "error: missing diagnostic id $id for $label" >&2; exit 1; }
  if grep -Eq "Warning : \\[$id\\]" "$log"; then
    echo "error: expected error severity for $id in $label" >&2
    exit 1
  fi
  grep -Eq "$trigger" "$log" || { echo "error: missing diagnostic trigger for $label" >&2; exit 1; }
}

run_warning_case() {
  local fixture="$1"
  local hxml="$2"
  local id="$3"
  local trigger="$4"
  local label="$5"
  local location="${6:-}"
  local log="$tmp_root/${label}.log"
  local out="$tmp_root/${label}-out"
  if ! (cd "$root_dir/$fixture" && "$haxe_bin" "$hxml" -D rust_no_build -D "rust_output=$out") >"$log" 2>&1; then
    echo "error: expected diagnostic warning rather than error for $label" >&2
    exit 1
  fi
  grep -Eq "Warning : \\[$id\\]" "$log" || { echo "error: missing warning severity/id $id for $label" >&2; exit 1; }
  grep -Eq "$trigger" "$log" || { echo "error: missing warning trigger for $label" >&2; exit 1; }
  if [[ -n "$location" ]] && ! grep -Eq "$location" "$log"; then
    echo "error: missing warning source anchor for $label" >&2
    exit 1
  fi
}

run_error_case test/negative/profile_removed_idiomatic compile.hxml HXRS-PROFILE-UNKNOWN 'Expected portable\|metal' profile-unknown
run_warning_case test/negative/metal_dynamic_access compile.fallback.hxml HXRS-PROFILE-CONTRACT-WARNING 'metal profile forbids haxe\.DynamicAccess' profile-warning
run_error_case test/negative/metal_no_hxrt_requires_metal compile.hxml HXRS-NO-HXRT-REQUIRES-METAL 'requires `-D reflaxe_rust_profile=metal`' no-hxrt-profile
run_error_case test/negative/metal_no_hxrt_dynamic_boundary compile.hxml HXRS-NO-HXRT-ELIGIBILITY 'reasonKind `dynamic`' no-hxrt-eligibility
run_error_case test/negative/metal_no_hxrt_runtime_boundary compile.hxml HXRS-NO-HXRT-EMITTED-RUNTIME 'generated Rust still references `hxrt`' no-hxrt-emitted
run_error_case test/negative/async_main_boundary compile.hxml HXRS-ASYNC-MAIN-SYNC '`main` must stay synchronous' async-main
run_error_case test/negative/metal_ref_alias_return_escape compile.hxml HXRS-BORROW-REGION 'returned borrow-only alias' borrow-region
run_warning_case test/negative/portable_native_import_strict compile.warn.hxml HXRS-NATIVE-IMPORT-WARNING 'portable contract imported native target modules' native-import-warning
run_error_case test/negative/portable_native_import_strict compile.hxml HXRS-NATIVE-IMPORT-ERROR 'portable contract imported native target modules' native-import-error
run_error_case test/negative/internal_hxrt_helper_import compile.hxml HXRS-INTERNAL-HELPER-IMPORT 'application code cannot import internal framework helper' internal-helper-import
run_error_case test/negative/recursive_inline_local compile.hxml HXRS-TYPED-BODY-UNREADABLE 'Inline function cannot be recursive' recursive-inline-local
run_error_case test/negative/recursive_inline_local_init compile.hxml HXRS-TYPED-BODY-UNREADABLE 'typed declaration of class `Main`' recursive-inline-local-init
run_error_case test/negative/rust_cargo_metadata_arity compile.hxml HXRS-METADATA-ARITY '`@:rustCargo` requires a single parameter' metadata-arity
run_error_case test/negative/rust_generic_metadata_value compile.hxml HXRS-METADATA-VALUE '`@:rustGeneric` must be a string or array of strings' metadata-value
run_error_case test/negative/rust_impl_invalid_trait_path compile.hxml HXRS-METADATA-VALUE 'Invalid `@:rustImpl` trait path syntax' rust-impl-trait-path
run_error_case test/negative/rust_impl_invalid_for_type compile.hxml HXRS-METADATA-VALUE 'Invalid `@:rustImpl` `forType` syntax' rust-impl-for-type
run_error_case test/negative/rust_impl_invalid_body_value compile.hxml HXRS-METADATA-VALUE '`@:rustImpl` second parameter must be a compile-time string body' rust-impl-body-value
run_error_case test/negative/rust_impl_invalid_arity compile.hxml HXRS-METADATA-ARITY '`@:rustImpl` accepts one marker/object parameter or exactly two string parameters' rust-impl-arity
run_error_case test/negative/rust_test_metadata_placement compile.hxml HXRS-METADATA-PLACEMENT 'must live in non-main classes' metadata-placement
run_error_case test/negative/rust_cargo_structured_conflict compile.hxml HXRS-CARGO-DEPENDENCY-CONFLICT 'Conflicting `@:rustCargo` version' cargo-conflict
run_error_case test/negative/dynamic_field_assignop compile.hxml HXRS-DYNAMIC-FIELD-OPERATOR 'Decode the field to `Int`, `Float`, or `String`.*write it back explicitly' dynamic-field-assignop
run_error_case test/negative/dynamic_field_unop compile.hxml HXRS-DYNAMIC-FIELD-OPERATOR 'Decode the field to `Int`, `Float`, or `String`.*write it back explicitly' dynamic-field-unop
run_error_case test/negative/captured_cell_mutable_borrow compile.hxml HXRS-CAPTURED-CELL-MUTABLE-BORROW 'Cannot take a mutable Rust borrow of `value`.*Copy it to a plain local' captured_cell_mutable_borrow
run_error_case test/negative/captured_cell_mutable_borrow_string compile.hxml HXRS-CAPTURED-CELL-MUTABLE-BORROW 'Cannot take a mutable Rust borrow of `text`' captured_cell_mutable_borrow_string
run_error_case test/negative/field_mutable_borrow compile.hxml HXRS-FIELD-MUTABLE-BORROW 'Cannot take a mutable Rust borrow of the field `x`.*write the result back' field_mutable_borrow
run_error_case test/negative/field_mutable_borrow_struct_in_class compile.hxml HXRS-FIELD-MUTABLE-BORROW 'Cannot take a mutable Rust borrow of the field `a`' field_mutable_borrow_struct_in_class
run_error_case test/negative/field_mutating_call_getter compile.hxml HXRS-FIELD-MUTATING-CALL 'Cannot call the mutating method `push` on `items`: it is read through a getter.*assign the local back' field_mutating_call_getter
run_error_case test/negative/field_mutating_call_nullable compile.hxml HXRS-FIELD-MUTATING-CALL 'Cannot call the mutating method `push` on `items`: it is nullable' field_mutating_call_nullable
run_error_case test/negative/field_mutating_call_array compile.hxml HXRS-FIELD-MUTATING-CALL 'Cannot call the mutating method `push` on an array element' field_mutating_call_array
run_error_case test/negative/field_mutating_call_anon compile.hxml HXRS-FIELD-MUTATING-CALL 'Cannot call the mutating method `push` on `values`: it is a field of an anonymous structure' field_mutating_call_anon
run_error_case test/negative/shared_nullable_array compile.hxml HXRS-SHARED-ARRAY-ELEMENTS 'Main\.hx:8: .*`Array<Null<Int>>` is used as `Array<Int>`.*Pass a copy with' shared_nullable_array
run_error_case test/negative/shared_nullable_array_in_record compile.hxml HXRS-SHARED-ARRAY-ELEMENTS 'Main\.hx:5: .*`Array<Int>` is used as `Array<Null<Int>>`.*Pass a copy with' shared_nullable_array_in_record
run_error_case test/negative/shared_array_cast_to_untyped compile.hxml HXRS-SHARED-ARRAY-ELEMENTS 'Main\.hx:5: .*`Array<Int>` is used as `Array<Dynamic>`.*Pass a copy with' shared_array_cast_to_untyped
run_error_case test/negative/shared_array_left_loop compile.hxml HXRS-SHARED-ARRAY-ELEMENTS 'Main\.hx:8: .*`Array<Null<Int>>` is used as `Array<Int>`' shared_array_left_loop
run_error_case test/negative/shared_array_loop_condition compile.hxml HXRS-SHARED-ARRAY-ELEMENTS 'Main\.hx:7: .*`Array<Null<Int>>` is used as `Array<Int>`' shared_array_loop_condition
run_error_case test/negative/record_constraints_disagree compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:25: .*declare its method `pick` as `\(\) -> Animal` and as `\(\) -> Dog`' record_constraints_disagree
run_error_case test/negative/record_function_variable_type compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:15: .*`size` of `Holder` is a variable that holds `\(\) -> Int`' record_function_variable_type
run_error_case test/negative/record_function_variable_type compile.constraint.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:18: .*`size` of `Holder` is a variable that holds `\(\) -> Int`' record_function_variable_constraint
run_error_case test/negative/recursive_abstract compile.hxml HXRS-RECURSIVE-ABSTRACT 'Main\.hx:[0-9]+: .*`Tree` is an abstract over a type that contains it again' recursive_abstract
run_error_case test/negative/recursive_abstract compile.function.hxml HXRS-RECURSIVE-ABSTRACT 'FunctionMain\.hx:[0-9]+: .*`Step` is an abstract over a type that contains it again' recursive_function_abstract
run_error_case test/negative/untyped_array_as_typed compile.hxml HXRS-SHARED-ARRAY-ELEMENTS 'Main\.hx:8: .*`Array<Dynamic>` is used as `Array<Int>`.*Pass a new array with typed elements' untyped_array_as_typed
run_error_case test/negative/nullable_type_argument compile.hxml HXRS-NULLABLE-TYPE-ARGUMENT 'Main\.hx:15: .*`Cell<Null<Int>>` is used as `Cell<Int>`.*new Cell<Int>' nullable_type_argument
run_error_case test/negative/nullable_type_argument_nested compile.hxml HXRS-NULLABLE-TYPE-ARGUMENT 'Main\.hx:4: .*`Cell<Null<Int>>` is used as `Cell<Int>`' nullable_type_argument_nested
run_error_case test/negative/local_generic_function compile.hxml HXRS-LOCAL-GENERIC-FUNCTION 'Main\.hx:7: .*local function `last<T>` has type parameters.*static function of the class' local_generic_function
run_error_case test/negative/type_create_enum_unsupported compile.hxml HXRS-REFLECTION-UNSUPPORTED 'Type\.createEnum is outside the admitted reflection contract' reflection-create-enum
run_error_case test/negative/type_create_empty_instance_unsupported compile.hxml HXRS-REFLECTION-UNSUPPORTED 'Type\.createEmptyInstance is outside the admitted reflection contract' reflection-create-empty-instance
run_error_case test/negative/rust_struct_shape_not_final compile.hxml HXRS-RUST-STRUCT-SHAPE 'must be declared `final class`' rust-struct-shape
run_error_case test/negative/rust_struct_use_equality compile.hxml HXRS-RUST-STRUCT-USE 'compare Haxe class instances by identity' rust-struct-use
run_error_case test/negative/generic_dynamic_borrowed_argument compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:12: .*`rust\.Ref<Int>` cannot be the type parameter `T` of `Main\.box`.*Main\.hx:6: .*scoped Rust borrow' generic-dynamic-borrowed-argument
run_error_case test/negative/generic_dynamic_enum_without_text compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:16: .*type parameter `T` of `Main\.through`.*Main\.hx:8: .*has no Haxe text' generic-dynamic-enum-without-text
run_error_case test/negative/generic_dynamic_explicit_bounds compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:[34]: .*bounds of `Main\.box` must include `<T: crate::hx_box::HxBox>`' generic-dynamic-explicit-bounds
run_error_case test/negative/generic_equality_explicit_bounds compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:[34]: .*bounds of `Main\.same` must include `<T: PartialEq>`, because two values of `T` are compared at Main\.hx:5' generic-dynamic
run_error_case test/negative/generic_dynamic_builtin_option compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:10: .*no single conversion' generic-dynamic-builtin-option
run_error_case test/negative/generic_function_option_and_null compile.hxml HXRS-GENERIC-DYNAMIC-VALUE 'Main\.hx:9: .*it is the same type as .*`None` is not null' generic-function-option-and-null
run_error_case test/negative/generic_dynamic_module_name compile.hxml HXRS-GENERATED-MODULE-PATH-CONFLICT 'HxBox\.hx:2: .*class `HxBox` and the compiler.*both need Rust module `hx_box`' generic-dynamic-module-name
run_error_case test/negative/generic_dynamic_struct_argument compile.hxml HXRS-RUST-STRUCT-USE 'Main\.hx:21: .*generic function `Main\.box`' generic-dynamic-struct-argument
run_error_case test/negative/enum_field_unassigned compile.hxml HXRS-ENUM-FIELD-UNASSIGNED 'Main\.hx:10: .*Enum field `later` would have no value: the constructor can finish without assigning it' enum-field-unassigned
run_error_case test/negative/enum_field_unassigned compile.static.hxml HXRS-ENUM-FIELD-UNASSIGNED 'Main\.hx:21: .*Enum field `shared` would have no value: it has no initial value' enum-field-unassigned-static
run_error_case test/negative/send_sync_borrow_capture compile.hxml HXRS-SEND-SYNC-ERROR 'captures `borrowed` with borrowed type `rust\.Ref<T>`' send-sync-error
run_warning_case test/negative/send_sync_borrow_capture compile.warn.hxml HXRS-SEND-SYNC-WARNING 'captures `borrowed` with borrowed type `rust\.Ref<T>`' send-sync-warning '^Main\.hx:[0-9]+: characters [0-9]+-[0-9]+ : Warning : \[HXRS-SEND-SYNC-WARNING\]'

echo "[diagnostic-contract-runtime] OK (identifier + severity + trigger fixtures)"
