# Semantic Confidence Summary

This file is generated deterministically by `node scripts/ci/generate-semantic-confidence-summary.js --write`.

## Why

Reviewers need a machine-generated answer to a narrow question: what is compile-covered, what is backed by targeted semantic/runtime parity, and what is still only snapshot/smoke confidence?

## What

This summary rolls up the current evidence buckets without pretending that Tier2 inventory closure or a green harness automatically imply blanket runtime parity.

## How

- Reads Tier1/Tier2 module lists and the portable stdlib candidate audit.
- Discovers semantic-diff / lane-diff / snapshot case counts directly from the repo.
- Categorizes explicit high-risk buckets with file-backed evidence references.
- Reads the public compatibility operation graph plus its checked evidence policy and reports proof gaps without duplicating the full operation inventory.
- Emits stable JSON/Markdown with no timestamps or machine-local paths.

## Coverage Counts

- Tier1 sweep modules: `100`
- Tier2 sweep modules: `225`
- Portable candidate importable modules: `184`
- Portable candidate covered in Tier2: `184`
- Portable candidate missing from Tier2: `0`
- Portable semantic-diff cases: `631`
- Lane semantic-diff cases: `2`
- Snapshot cases: `172`
- Compile/inventory buckets: `2`
- Targeted semantic/runtime buckets: `8`
- Snapshot/smoke-only buckets: `7`
- Operations exposed by portable candidate/admitted types: `647`
- Operations satisfying executable proof: `73`
- Explicitly qualified operations: `505`
- Qualified operations still missing executable proof: `459`
- Operations missing required proof: `572`
- Explicitly excluded operations retained in coverage: `2`

## Portable Scope

- Included roots: `Std`, `StringTools`, `Math`, `Date`, `haxe.`, `sys.`
- Excluded target-specific prefixes: `cpp.`, `cs.`, `hl.`, `java.`, `js.`, `jvm.`, `lua.`, `neko.`, `php.`, `python.`, `rust.`

## Checked Evidence Commands

These exact commands are owned by the evidence adapters. Package script bodies must match the checked runner commands before any operation can be covered.

- `file:test/semantic_diff/int64_parity`: `python3 test/run-semantic-diff.py --evidence-case int64_parity`
- `file:test/semantic_diff/json_stringify_replacer`: `python3 test/run-semantic-diff.py --evidence-case json_stringify_replacer`
- `file:test/semantic_diff/sys_getenv_null`: `python3 test/run-semantic-diff.py --evidence-case sys_getenv_null`
- `test:portable-sys-failures`: `python3 scripts/ci/check-portable-sys-failures.py`
- `test:public-compatibility`: `node test/scripts/public-compatibility-manifest.test.js`
- `test:thread-event-loop-lifecycle`: `python3 scripts/ci/check-thread-event-loop-lifecycle.py`

## Compile / Inventory Closure

### Portable stdlib inventory closure
- Class: `compile_inventory`
- Scope: Portable upstream std roots (`Std`, `StringTools`, `Math`, `Date`, `haxe.*`, `sys.*`)
- Evidence:
  - `test/upstream_std_modules.txt`
  - `test/upstream_std_modules_tier2.txt`
  - `docs/portable-stdlib-candidates.json`
  - `scripts/ci/audit-upstream-stdlib-candidates.js`
- Commands:
  - `bash test/run-upstream-stdlib-sweep.sh`
  - `bash test/run-upstream-stdlib-sweep.sh --tier tier2`
  - `npm run guard:stdlib-candidates`
  - `npm run guard:stdlib-candidate-gap`
- Notes: Strong inventory and compile/fmt/check closure. Not blanket runtime semantic parity.

### Family std governance sync
- Class: `compile_inventory`
- Scope: Local family bootstrap + pin synchronization
- Evidence:
  - `family/family_std_pin.json`
  - `test/portable_allowlist.json`
  - `test/portable_conformance_tier1.json`
  - `tools/family_std_sync.py`
  - `family/reflaxe.family.std/tools/verify_family_std.py`
- Commands:
  - `npm run test:family-stdlib-bootstrap`
  - `npm run test:family-stdlib-sync`
- Notes: Governance and contract sync proof. Not runtime proof by itself.

## Targeted Semantic / Runtime Parity

### Portable core contract semantics
- Class: `targeted_semantic_parity`
- Scope: Null strings, typed/dynamic exceptions, class/interface subtype-aware catches, generic base/interface specialization, inherited self-to-interface coercion, typed nullable/reusable array literals, anonymous-record and structural-iterator aliasing/identity, typed Array/DynamicAccess/Unicode-string Iterator/KeyValueIterator helper boundaries, numeric and String array updates, pre-RHS concrete/polymorphic/static/anonymous field updates, typed property updates, virtual dispatch, env vars, function-value parity, portable Option/Result
- Evidence:
  - `test/semantic_diff/null_string_concat`
  - `test/semantic_diff/exceptions_typed_dynamic`
  - `test/semantic_diff/typed_catch_interface`
  - `test/semantic_diff/typed_catch_subclass`
  - `test/semantic_diff/generic_base_specialization`
  - `test/semantic_diff/generic_interface_specialization`
  - `test/semantic_diff/inherited_interface_self_coercion`
  - `test/semantic_diff/array_index_updates`
  - `test/semantic_diff/array_string_element_append`
  - `test/semantic_diff/nullable_array_literals`
  - `test/semantic_diff/anonymous_key_value_aliasing`
  - `test/semantic_diff/anonymous_iterator_aliasing`
  - `test/semantic_diff/iterator_helper_boundary`
  - `test/semantic_diff/array_key_value_iterator_boundary`
  - `test/semantic_diff/dynamic_access_iterator_boundary`
  - `test/semantic_diff/unicode_string_iterator_boundary`
  - `test/semantic_diff/field_compound_rhs_mutation`
  - `test/semantic_diff/polymorphic_field_updates`
  - `test/semantic_diff/static_field_updates`
  - `test/semantic_diff/static_property_updates`
  - `test/semantic_diff/virtual_dispatch`
  - `test/semantic_diff/sys_getenv_null`
  - `test/semantic_diff/function_value_mutable_callbacks`
  - `test/semantic_diff/closure_capture_mutation`
  - `test/semantic_diff/this_method_closure`
  - `test/semantic_diff/portable_option_result_basics`
  - `test/snapshot/array_shift_nullable_class_return`
- Commands:
  - `npm run test:semantic-diff`
  - `bash test/run-snapshots.sh --case array_shift_nullable_class_return`
- Notes: These are the current backbone portable semantic fixtures, not a claim about every portable surface.

### Portable vs `@:rustMetal` lane stability
- Class: `targeted_semantic_parity`
- Scope: Lane-clean programs must keep portable semantics when metal lanes are introduced
- Evidence:
  - `test/semantic_diff_lanes/lane_clean_arithmetic`
  - `test/semantic_diff_lanes/lane_clean_dispatch`
- Commands:
  - `npm run test:semantic-diff:lanes`
- Notes: Lane cleanliness is enforced separately; this bucket proves semantic stability for lane-clean programs.

### Dynamic / reflection / exception boundary behavior
- Class: `targeted_semantic_parity`
- Scope: High-risk dynamic receiver, reflection, and thrown Dynamic payload paths
- Evidence:
  - `test/semantic_diff/reflect_dynamic_receivers`
  - `test/semantic_diff/type_reflection_registry`
  - `test/semantic_diff/exception_dynamic_payload`
  - `test/semantic_diff/typed_catch_interface`
  - `test/semantic_diff/typed_catch_subclass`
  - `test/snapshot/reflect_basic`
  - `test/snapshot/reflect_compare_sort`
  - `test/snapshot/catch_dynamic`
  - `test/runtime_e2e/reflection_framework_failure`
  - `test/negative/type_create_enum_unsupported`
  - `test/negative/type_create_empty_instance_unsupported`
- Commands:
  - `npm run test:semantic-diff`
  - `npm run test:reflection-contract`
  - `bash test/run-snapshots.sh --case reflect_basic`
  - `bash test/run-snapshots.sh --case reflect_compare_sort`
  - `bash test/run-snapshots.sh --case catch_dynamic`
- Notes: Targeted proof only. The compiler-generated closed reflection registry covers admitted public non-extern class/enum name resolution, secondary-type runtime names, enum constructor order, null-on-missing, and single evaluation. Dynamic construction is excluded: direct application calls fail with a stable diagnostic and retained framework branches throw a Haxe-catchable operation-specific error. Emitted non-generic class and interface hierarchies have subtype-aware typed catch parity; exact-type limits remain for generic classes and payloads without emitted subtype metadata.

### Portable stdlib runtime hotspots
- Class: `targeted_semantic_parity`
- Scope: Bytes, Json replacer, Int64, String substring, and iterator runtime behavior
- Evidence:
  - `test/semantic_diff/bytes_extended_api`
  - `test/semantic_diff/json_stringify_replacer`
  - `test/semantic_diff/int64_parity`
  - `test/semantic_diff/map_key_value_iterator_manual`
  - `test/snapshot/string_substring`
- Commands:
  - `npm run test:semantic-diff`
  - `bash test/run-snapshots.sh --case string_substring`
- Notes: Focused runtime parity on stdlib families that recently moved from stubs/workarounds to real support. String.substring coverage is snapshot-backed generated Rust plus stdout proof for bounded ASCII and start/end swap behavior.

### Portable Sys and standard-stream failure boundaries
- Class: `targeted_semantic_parity`
- Scope: POSIX invalid cwd/environment input, direct-spawn failure, broken stdout/stderr, stdin error versus EOF, and explicit cpuTime non-admission
- Evidence:
  - `test/semantic_diff/sys_core_failure_paths`
  - `test/runtime_e2e/portable_sys_failures`
  - `runtime/hxrt/src/sys.rs`
- Commands:
  - `python3 test/run-semantic-diff.py --case sys_core_failure_paths`
  - `python3 scripts/ci/check-portable-sys-failures.py`
- Notes: The full subprocess command is operation evidence only on POSIX and fails elsewhere instead of treating skipped descriptor cases as proof. Invalid cwd follows the Haxe oracle. Malformed environment input and direct executable spawn failure are documented Rust-target catchable errors. Real process descriptors prove that direct Sys.print and stdout/stderr writeBytes failures are typed haxe.io.Error, stdin read errors are not EOF, and execution continues after each caught failure. Flush failure remains unproved. Sys.cpuTime remains experimental until a real process CPU clock is implemented.

### Process failure / exit behavior
- Class: `targeted_semantic_parity`
- Scope: stdout/stderr/exit-code and kill handling in portable process flows
- Evidence:
  - `test/semantic_diff/sys_process_failure_paths`
- Commands:
  - `python3 test/run-semantic-diff.py --case sys_process_failure_paths`
- Notes: Targeted parity only. This does not imply blanket cross-platform process semantics.

### Network failure-path behavior
- Class: `targeted_semantic_parity`
- Scope: TCP select/connect-failure behavior on portable socket flows
- Evidence:
  - `test/semantic_diff/sys_net_failure_paths`
- Commands:
  - `python3 test/run-semantic-diff.py --case sys_net_failure_paths`
- Notes: TCP failure-path parity is covered. UDP and broader platform-specific behavior still sit in the smoke bucket.

### HTTP callback / status / error boundary behavior
- Class: `targeted_semantic_parity`
- Scope: Local-server callback, status, body, and connection-failure behavior for portable `sys.Http`
- Evidence:
  - `test/semantic_diff/sys_http_callback_contract`
  - `test/snapshot/sys_http_smoke`
  - `test/snapshot/http_base_override_contract`
- Commands:
  - `python3 test/run-semantic-diff.py --case sys_http_callback_contract`
  - `bash test/run-snapshots.sh --case sys_http_smoke`
  - `bash test/run-snapshots.sh --case http_base_override_contract`
- Notes: Targeted local-server proof for `onStatus(...)`, `onData(...)`, and connection-failure `onError(...)` routing. Multipart/request-assembly confidence still relies on the snapshot/smoke bucket, and this is not blanket host/network semantic parity.

## Snapshot / Smoke Only

### Generic helper payload-bound shape
- Class: `snapshot_or_smoke_only`
- Scope: Generated Rust signatures for method-level generics that mention bounded generated class payloads
- Evidence:
  - `test/snapshot/generic_helper_payload_bounds`
  - `test/snapshot/generic_function_type_params`
- Commands:
  - `bash test/run-snapshots.sh --case generic_helper_payload_bounds`
  - `bash test/run-snapshots.sh --case generic_function_type_params`
- Notes: Snapshot-backed generated-shape proof. Helper methods returning or reading generated class payloads propagate required class bounds, while unconstrained Option<T> helpers remain bare.

### HTTP portable smoke coverage
- Class: `snapshot_or_smoke_only`
- Scope: Portable HTTP request/response shape and generated Rust behavior
- Evidence:
  - `test/snapshot/sys_http_smoke`
  - `test/snapshot/http_base_override_contract`
- Commands:
  - `bash test/run-snapshots.sh --case sys_http_smoke`
  - `bash test/run-snapshots.sh --case http_base_override_contract`
- Notes: Snapshot-backed smoke confidence covering multipart/request assembly, duplicate response headers, nullable missing-header lookup, and the HttpBase callback contract. Combine with the targeted semantic `sys_http_callback_contract` fixture for the current honest proof boundary.

### SSL/TLS snapshot smoke coverage
- Class: `snapshot_or_smoke_only`
- Scope: SNI certificate selection and generated Rust/runtime shape
- Evidence:
  - `test/snapshot/sys_ssl_sni`
- Commands:
  - `bash test/run-snapshots.sh --case sys_ssl_sni`
- Notes: Snapshot-backed smoke confidence for the generated/buildable SNI certificate-selection path. Not blanket TLS parity.

### Experimental Rust-first async preview
- Class: `snapshot_or_smoke_only`
- Scope: Implemented `metal` + `hxrt` preview shapes (`Async.blockOn`, async helpers, generated-class instance methods)
- Evidence:
  - `test/snapshot/async_entry_boundary`
  - `test/snapshot/async_instance_method`
  - `test/snapshot/async_retry`
  - `test/snapshot/async_select`
  - `test/snapshot/rust_async_tasks`
  - `examples/async_retry_pipeline`
  - `test/negative/async_main_boundary`
  - `test/negative/async_constructor_contract`
  - `test/negative/async_preview_removed`
- Commands:
  - `bash test/run-snapshots.sh --case async_entry_boundary`
  - `bash test/run-snapshots.sh --case async_instance_method`
  - `bash test/run-snapshots.sh --case rust_async_tasks`
  - `bash scripts/ci/check-metal-policy.sh`
- Notes: Backed by dedicated entry-boundary and receiver-shape fixtures plus negative boundary guards. This proves the listed codegen shapes, not task panic/throw mapping, cancellation/join/drop, resource release, shutdown, bounded-worker ownership, nested-runtime behavior, or adapter isolation. The surface remains experimental and outside stable-major admission.

### Thread/EventLoop/thread-pool scheduler proof
- Class: `snapshot_or_smoke_only`
- Scope: Direct `sys.thread.EventLoop`, thread-pool helpers, and narrower MainLoop proof on the Rust target
- Evidence:
  - `test/runtime_e2e/thread_event_loop_lifecycle`
  - `test/snapshot/sys_thread_event_loop`
  - `test/snapshot/sys_thread_event_loop_repeat_cancel`
  - `test/snapshot/sys_thread_deque_basic`
  - `test/snapshot/sys_thread_elastic_thread_pool_smoke`
  - `test/snapshot/haxe_mainloop_entrypoint_basic`
  - `test/snapshot/haxe_mainloop_entrypoint_thread_bridge`
  - `examples/sys_thread_smoke`
  - `examples/thread_pool_smoke`
- Commands:
  - `python3 scripts/ci/check-thread-event-loop-lifecycle.py`
  - `bash test/run-snapshots.sh --case sys_thread_event_loop`
  - `bash test/run-snapshots.sh --case sys_thread_event_loop_repeat_cancel`
  - `bash test/run-snapshots.sh --case sys_thread_deque_basic`
  - `bash test/run-snapshots.sh --case sys_thread_elastic_thread_pool_smoke`
  - `bash test/run-snapshots.sh --case haxe_mainloop_entrypoint_basic`
  - `bash test/run-snapshots.sh --case haxe_mainloop_entrypoint_thread_bridge`
  - `bash scripts/ci/windows-smoke.sh`
  - `npm run test:all`
- Notes: Spawned-thread cleanup, dead-send rejection, repeat callback unwind/cancel state, and promise balance have isolated target-process proof. Direct EventLoop ops also include repeating callback `repeat(...)/cancel(...)` snapshots, and `Deque`, `FixedThreadPool`, and `ElasticThreadPool` have Rust-target smoke proof. Read `docs/concurrency-posture.md` for the canonical stable/preview/caveat classification. Broader `haxe.MainLoop` / `haxe.EntryPoint` semantics are still not claimed as `--interp`-backed semantic parity.

### Database/native-environment smoke coverage
- Class: `snapshot_or_smoke_only`
- Scope: DB bindings that depend on native libraries and destination environment setup
- Evidence:
  - `test/snapshot/sys_db_mysql_compile`
  - `test/snapshot/sys_db_sqlite_smoke`
- Commands:
  - `bash test/run-snapshots.sh --case sys_db_mysql_compile`
  - `bash test/run-snapshots.sh --case sys_db_sqlite_smoke`
- Notes: SQLite currently has runtime smoke proof via the `:memory:` snapshot, while MySQL is compile-only dependency/codegen coverage. Useful environment-sensitive evidence, not broad runtime parity.

### Platform-sensitive Windows smoke
- Class: `snapshot_or_smoke_only`
- Scope: Curated sys IO/net/thread scenarios on Windows
- Evidence:
  - `scripts/ci/windows-smoke.sh`
  - `.github/workflows/ci.yml`
  - `.github/workflows/weekly-ci-evidence.yml`
- Commands:
  - `bash scripts/ci/windows-smoke.sh`
- Notes: Important platform confidence signal. Still a curated smoke subset, not blanket Windows parity.

## Discovered Semantic-Diff Suites

- Portable semantic-diff cases (631): `abstract_class_methods`, `abstract_increment`, `abstract_over_nullable`, `abstract_over_nullable_metal`, `all_enums`, `analyzer_split_array_locals`, `anon_dynamic_field_writes`, `anon_field_operand_order`, `anonymous_iterator_aliasing`, `anonymous_key_value_aliasing`, `array_field_operations`, `array_field_operations_metal`, `array_index_updates`, `array_iterator_results`, `array_iterator_results_metal`, `array_iterator_steps`, `array_iterator_steps_metal`, `array_join_element_kinds`, `array_join_element_kinds_metal`, `array_key_value_iterator_boundary`, `array_key_value_iterator_results`, `array_key_value_iterator_results_metal`, `array_read_into_nullable`, `array_read_into_nullable_metal`, `array_read_outside`, `array_read_outside_metal`, `array_resize_elements`, `array_resize_elements_metal`, `array_sort_comparator`, `array_sort_comparator_metal`, `array_string_element_append`, `assigned_in_try`, `assignment_order`, `assignment_order_metal`, `assignment_value_types`, `assignment_value_types_metal`, `assignment_value_untyped`, `assignment_values`, `assignment_values_metal`, `bytes_extended_api`, `bytes_input_and_html`, `bytes_input_and_html_metal`, `bytes_read_while_changed`, `bytes_read_while_changed_metal`, `call_reads_changed_object`, `captured_local_updates`, `captured_numeric_compound`, `captured_read_order`, `captured_read_shapes`, `cast_to_type_parameter`, `cast_to_type_parameter_metal`, `catch_runtime_error_text`, `catch_runtime_error_text_metal`, `checked_object_cast`, `checked_object_cast_metal`, `child_interface_inheritance`, `child_interface_inheritance_metal`, `class_ancestor_upcast`, `class_record_fields`, `class_record_fields_metal`, `class_to_string`, `class_trait_interface_upcast`, `class_trait_interface_upcast_metal`, `classes_named_like_rust`, `closure_block_result`, `closure_block_result_metal`, `closure_block_return`, `closure_branch_return`, `closure_capture_mutation`, `closure_captured_parameters`, `closure_return_shared`, `closure_return_this_nested`, `closure_string_reuse`, `closure_string_reuse_metal`, `concat_operand_order`, `constrained_parameters`, `constrained_parameters_metal`, `constructor_assigns_argument`, `constructor_assigns_argument_metal`, `constructor_early_return`, `constructor_early_return_metal`, `constructor_new_into_polymorphic_field`, `constructor_new_into_polymorphic_field_metal`, `constructor_statement_order`, `constructor_statement_order_metal`, `constructor_super_order`, `copy_assignment_value`, `covariant_override_polymorphic`, `covariant_results`, `covariant_results_metal`, `default_arguments`, `discarded_assignments`, `discarded_assignments_metal`, `downcast_results`, `downcast_results_metal`, `dynamic_access_iterator_boundary`, `dynamic_class_field_subclass_write`, `dynamic_class_field_subclass_write_metal`, `dynamic_class_fields`, `dynamic_enum_equality`, `dynamic_enum_equality_metal`, `dynamic_function_call`, `dynamic_function_call_metal`, `dynamic_function_values`, `dynamic_function_values_metal`, `dynamic_generic_function`, `dynamic_generic_function_metal`, `dynamic_map_values`, `dynamic_map_values_metal`, `dynamic_method_call`, `dynamic_method_call_metal`, `dynamic_method_slots`, `dynamic_method_slots_metal`, `dynamic_null_returns`, `dynamic_null_to_object`, `dynamic_null_to_object_metal`, `dynamic_number_conversions`, `dynamic_numeric_operators`, `dynamic_pair_values`, `dynamic_pair_values_metal`, `dynamic_string_members`, `dynamic_to_class`, `dynamic_to_class_metal`, `dynamic_to_function_type`, `dynamic_to_function_type_metal`, `dynamic_to_string`, `either_values`, `either_values_metal`, `empty_enum_case_untyped`, `enum_case_branch_results`, `enum_case_nullable_untyped`, `enum_case_nullable_value`, `enum_case_nullable_value_metal`, `enum_case_untyped_values`, `enum_circles`, `enum_circles_metal`, `enum_field_start`, `enum_field_start_metal`, `enum_named_option`, `enum_null_values`, `enum_object_and_function_args`, `enum_object_and_function_args_metal`, `enum_parameter_defaults`, `enum_parameter_defaults_metal`, `enum_parameter_null_defaults`, `enum_value`, `enum_value_arguments`, `enum_value_text`, `enum_value_text_metal`, `enum_values_as_untyped`, `enum_values_as_untyped_metal`, `ereg_api`, `ereg_api_metal`, `ereg_patterns`, `ereg_spaced_patterns`, `evaluation_order`, `everyday_abstract_types`, `everyday_abstract_types_metal`, `everyday_abstracts`, `everyday_abstracts_metal`, `everyday_accounts`, `everyday_adventure`, `everyday_algorithms`, `everyday_bank`, `everyday_bank_metal`, `everyday_binary_codec`, `everyday_calendar`, `everyday_class_features`, `everyday_class_features_metal`, `everyday_closures_and_maps`, `everyday_collections`, `everyday_command_line`, `everyday_command_line_metal`, `everyday_containers`, `everyday_csv_report`, `everyday_csv_template`, `everyday_currying`, `everyday_dates_and_text`, `everyday_documents`, `everyday_dsl_builders`, `everyday_editor_commands`, `everyday_editor_commands_metal`, `everyday_entity_system`, `everyday_entity_system_metal`, `everyday_event_bus`, `everyday_event_bus_metal`, `everyday_exceptions`, `everyday_exceptions_metal`, `everyday_expression_parser`, `everyday_extensions`, `everyday_file_tree`, `everyday_files_and_bytes`, `everyday_futures`, `everyday_futures_metal`, `everyday_generic_repository`, `everyday_generic_trees`, `everyday_generic_trees_metal`, `everyday_graph_search`, `everyday_graph_search_metal`, `everyday_graphs`, `everyday_graphs_metal`, `everyday_inheritance`, `everyday_inventory`, `everyday_json_config`, `everyday_language`, `everyday_language_metal`, `everyday_layout`, `everyday_layout_metal`, `everyday_lazy_sequences`, `everyday_less_common_containers`, `everyday_linked_structures`, `everyday_linked_structures_metal`, `everyday_lru_cache`, `everyday_markdown`, `everyday_matrices`, `everyday_matrices_metal`, `everyday_matrix_and_bytes`, `everyday_middleware`, `everyday_middleware_metal`, `everyday_money_matrix`, `everyday_money_matrix_metal`, `everyday_number_tricks`, `everyday_number_tricks_metal`, `everyday_number_types`, `everyday_number_types_metal`, `everyday_observable_model`, `everyday_observable_model_metal`, `everyday_optional_records`, `everyday_path_search`, `everyday_pattern_matcher`, `everyday_plugin_registry`, `everyday_programs_eight`, `everyday_programs_eight_metal`, `everyday_programs_nine`, `everyday_programs_seven`, `everyday_programs_six`, `everyday_programs_six_metal`, `everyday_puzzles`, `everyday_repository`, `everyday_result_undo`, `everyday_result_undo_metal`, `everyday_sales_report`, `everyday_save_file`, `everyday_service_container`, `everyday_service_container_metal`, `everyday_settings`, `everyday_shape_family`, `everyday_shape_family_metal`, `everyday_shared_state`, `everyday_shared_state_metal`, `everyday_spreadsheet`, `everyday_spreadsheet_metal`, `everyday_stack_machine`, `everyday_state_machine`, `everyday_state_machine_metal`, `everyday_std_containers`, `everyday_template_engine`, `everyday_template_engine_metal`, `everyday_text_adventure`, `everyday_text_tools`, `everyday_text_tools_metal`, `everyday_threads`, `everyday_tiny_language`, `everyday_tokenizer_printer`, `everyday_undo_history`, `everyday_versions`, `everyday_worker_pool`, `exception_catch_values`, `exception_dynamic_payload`, `exception_rethrown_values`, `exception_rethrown_values_metal`, `exception_values`, `exception_values_metal`, `exceptions_typed_dynamic`, `field_compound_rhs_mutation`, `float_compound_int`, `function_signatures`, `function_signatures_metal`, `function_signatures_untyped`, `function_signatures_untyped_metal`, `function_value_branches`, `function_value_branches_metal`, `function_value_defaults`, `function_value_defaults_metal`, `function_value_mutable_callbacks`, `generic_array_of_objects_text`, `generic_array_of_objects_text_metal`, `generic_array_operations`, `generic_array_operations_metal`, `generic_array_resize`, `generic_array_resize_metal`, `generic_array_resize_text`, `generic_arrays_every_element`, `generic_arrays_to_untyped`, `generic_arrays_to_untyped_metal`, `generic_base_specialization`, `generic_class_instances`, `generic_class_statics`, `generic_class_template_equality`, `generic_class_template_equality_metal`, `generic_class_with_option`, `generic_code_never_called`, `generic_code_never_called_metal`, `generic_constructor_reads_json`, `generic_enum_array_values`, `generic_enum_parameters`, `generic_equality`, `generic_equality_metal`, `generic_field_start`, `generic_field_start_metal`, `generic_function_arguments`, `generic_function_arguments_metal`, `generic_function_fields`, `generic_function_fields_metal`, `generic_function_values`, `generic_function_values_metal`, `generic_functions_as_values`, `generic_functions_as_values_metal`, `generic_interface_arguments`, `generic_interface_arguments_metal`, `generic_interface_specialization`, `generic_interface_upcasts`, `generic_interface_upcasts_metal`, `generic_map_fields`, `generic_map_results`, `generic_map_results_metal`, `generic_nested_array_text`, `generic_nested_array_text_metal`, `generic_null_inherited`, `generic_null_inherited_metal`, `generic_null_members`, `generic_null_members_metal`, `generic_null_nested`, `generic_null_nested_metal`, `generic_null_results`, `generic_null_results_metal`, `generic_null_values`, `generic_null_values_metal`, `generic_nullable_argument`, `generic_nullable_argument_metal`, `generic_nullable_parameter`, `generic_nullable_parameter_metal`, `generic_nullable_record`, `generic_nullable_record_metal`, `generic_nullable_string_return`, `generic_number_class`, `generic_number_class_metal`, `generic_number_operands`, `generic_number_operands_metal`, `generic_number_subclass`, `generic_number_subclass_metal`, `generic_number_updates`, `generic_number_updates_metal`, `generic_numbers`, `generic_numbers_metal`, `generic_open_arguments`, `generic_open_arguments_metal`, `generic_optional_arguments`, `generic_optional_arguments_metal`, `generic_record_reads`, `generic_record_reads_metal`, `generic_recursive_enum`, `generic_recursive_enum_metal`, `generic_repeated_reads`, `generic_repeated_reads_metal`, `generic_subclass_inherited_fields`, `generic_subclass_inherited_fields_metal`, `generic_super_arguments`, `generic_super_arguments_metal`, `generic_type_registry`, `generic_type_registry_metal`, `generic_untyped_arrays`, `generic_untyped_arrays_metal`, `generic_value_into_dynamic`, `generic_value_into_dynamic_metal`, `generic_value_reuse`, `generic_value_reuse_metal`, `generic_value_to_string`, `generic_value_to_string_metal`, `import_alias_private_typedef`, `inferred_clone_value_struct`, `inferred_string_value_struct`, `inferred_value_struct`, `inferred_value_struct_reflection_name`, `inferred_value_struct_rejected`, `inherited_constructor_builds_text`, `inherited_constructor_builds_text_metal`, `inherited_field_initializers`, `inherited_field_initializers_metal`, `inherited_generic_defaults`, `inherited_generic_left_out`, `inherited_interface_self_coercion`, `inherited_method_bodies`, `inherited_shared_body`, `int64_parity`, `int_overflow_wrapping`, `int_remainder_overflow`, `int_remainder_overflow_metal`, `int_shift_captured`, `int_shift_compound_effects`, `int_shift_counts`, `int_shift_fields`, `int_to_float`, `int_to_float_metal`, `interface_defaults`, `interface_defaults_metal`, `interface_map_text`, `interface_map_text_metal`, `interface_variables`, `interface_variables_metal`, `is_of_class_variable`, `is_of_type_parameter`, `is_of_type_parameter_metal`, `is_of_type_typed_null`, `is_of_type_typed_null_metal`, `iterable_arguments`, `iterator_class_loops`, `iterator_class_loops_metal`, `iterator_helper_boundary`, `iterator_sources`, `iterator_sources_metal`, `json_beside_map`, `json_class_values`, `json_class_values_metal`, `json_map_in_class`, `json_map_in_class_metal`, `json_map_values`, `json_map_values_metal`, `json_maps_in_objects`, `json_maps_in_objects_metal`, `json_nested_arrays`, `json_stringify_replacer`, `json_whole_floats`, `lambda_all_functions`, `lambda_flatten_arrays`, `lambda_flatten_arrays_metal`, `lambda_functions`, `list_methods`, `list_methods_metal`, `local_array_owned`, `loop_array_changed_by_call`, `loop_array_changed_by_call_metal`, `main_class_instances`, `main_class_instances_metal`, `main_class_statics`, `map_copy_types`, `map_copy_types_metal`, `map_in_field`, `map_in_field_metal`, `map_key_value_iterator_manual`, `map_text`, `map_text_metal`, `map_write_in_branch`, `map_write_in_branch_metal`, `math_functions`, `missing_array_elements`, `missing_array_elements_metal`, `missing_switch_result`, `missing_switch_result_metal`, `nested_array_text`, `nested_array_text_metal`, `nested_text_limit`, `nested_text_limit_metal`, `nested_type_arguments`, `nested_type_arguments_metal`, `null_for_open_parameter`, `null_from_generic_branch`, `null_from_generic_branch_objects`, `null_from_generic_branch_objects_metal`, `null_number_arguments`, `null_number_arguments_metal`, `null_of_open_type`, `null_polymorphic_boundaries`, `null_polymorphic_values`, `null_reference_dynamic`, `null_string_concat`, `null_text_arguments`, `nullable_array_elements`, `nullable_array_elements_metal`, `nullable_array_literals`, `nullable_builtin_arguments`, `nullable_builtin_arguments_metal`, `nullable_enum_results`, `nullable_enum_results_metal`, `nullable_enum_switch`, `nullable_enum_switch_metal`, `nullable_enum_switches`, `nullable_generic_fields`, `nullable_generic_fields_metal`, `nullable_in_generics`, `nullable_in_generics_metal`, `nullable_number_arguments`, `nullable_number_literals`, `nullable_number_literals_metal`, `nullable_number_operators`, `nullable_number_order`, `nullable_number_updates`, `nullable_number_updates_metal`, `nullable_record_fields`, `nullable_record_fields_metal`, `nullable_subclass_into_interface_field`, `nullable_type_arguments`, `nullable_type_arguments_metal`, `nullable_typedef`, `nullable_typedef_metal`, `nullable_value_into_required_field`, `nullable_value_into_required_field_metal`, `object_as_record`, `object_as_record_metal`, `option_text`, `optional_anon_field_writes`, `optional_parameter_defaults`, `optional_parameter_defaults_metal`, `optional_text`, `optional_text_metal`, `overridden_optional_defaults`, `overridden_optional_defaults_metal`, `override_defaults`, `override_defaults_metal`, `parent_constructor_closures`, `parent_constructor_closures_metal`, `parent_constructor_parameters`, `parent_constructor_parameters_metal`, `polymorphic_field_updates`, `portable_option_result_basics`, `private_array_fields`, `private_array_fields_metal`, `private_array_objects`, `private_array_objects_metal`, `record_fields_read_again`, `record_object_field_untyped_write`, `record_object_field_untyped_write_metal`, `record_polymorphic_fields`, `recursive_enum_text`, `recursive_enum_text_metal`, `recursive_enum_values`, `recursive_enum_values_metal`, `recursive_record_generics`, `recursive_record_generics_metal`, `reflect_any_value`, `reflect_compare_text`, `reflect_dynamic_receivers`, `reflect_functions`, `reflect_properties`, `reflect_records`, `removed_traces`, `removed_traces_metal`, `rust_struct_mutable`, `rust_struct_value`, `shared_methods_with_renamed_carriers`, `shared_methods_with_renamed_carriers_metal`, `static_field_updates`, `static_property_updates`, `std_downcast`, `std_modules_by_default`, `std_parse_numbers`, `string_accumulators`, `string_buf_shared`, `string_buf_shared_metal`, `string_methods`, `string_substr_lengths`, `super_left_out_generic_argument`, `super_left_out_generic_argument_metal`, `switch_argument_boxing`, `switch_arm_reuse`, `switch_arm_reuse_metal`, `switch_result_from_closure`, `switch_result_from_closure_metal`, `sys_core_failure_paths`, `sys_getenv_null`, `sys_http_callback_contract`, `sys_net_failure_paths`, `sys_process_failure_paths`, `template_rendering`, `text_type_parameters`, `text_type_parameters_metal`, `this_method_closure`, `this_receiver_borrow`, `thread_local_values`, `trace_output`, `trace_output_metal`, `trait_method_carrier_names`, `try_body_exits`, `try_body_exits_metal`, `try_local_reuse`, `try_local_reuse_metal`, `try_value_conversion`, `try_value_conversion_metal`, `type_checks_of_standard_values`, `type_get_class`, `type_parameter_path_names`, `type_reflection_registry`, `type_typeof_kinds`, `typed_catch_base_carrier`, `typed_catch_base_carrier_metal`, `typed_catch_interface`, `typed_catch_subclass`, `typed_json`, `typed_json_metal`, `types_named_like_rust`, `unicode_string_iterator_boundary`, `unicode_string_methods`, `unset_fields_are_null`, `unset_fields_are_null_metal`, `untyped_array_elements`, `untyped_array_elements_metal`, `untyped_array_iterator`, `untyped_array_iterator_metal`, `untyped_array_write`, `untyped_array_write_metal`, `untyped_arrays`, `untyped_arrays_metal`, `untyped_conditional_values`, `untyped_downcast_and_xml_text`, `untyped_dynamic_methods`, `untyped_element_updates`, `untyped_enum_values`, `untyped_enum_values_metal`, `untyped_field_updates`, `untyped_null_reads`, `untyped_text_appends`, `untyped_value_as_parameter`, `untyped_value_as_parameter_metal`, `untyped_value_chains`, `untyped_value_reuse`, `unused_element_assignments`, `unused_element_assignments_metal`, `values_that_always_return`, `values_that_always_return_metal`, `virtual_dispatch`, `xml_read_write`
- Lane semantic-diff cases (2): `lane_clean_arithmetic`, `lane_clean_dispatch`

## Operation Proof Queue

The JSON artifact names every operation exposed by a portable candidate/admitted type. Qualification records platform or claim boundaries; it does not satisfy executable proof. The grouped queue below stays readable; each matching JSON group contains the exact operation IDs.

- `portable-core`: 113 operations missing `haxe_semantic_oracle`.
- `portable-reference-collections`: 99 operations missing `haxe_semantic_oracle`. Explicit qualification remains in force.
- `portable-mainloop`: 20 operations missing `lifecycle_subprocess`. Explicit qualification remains in force.
- `portable-exceptions`: 5 operations missing `haxe_semantic_oracle`. Explicit qualification remains in force.
- `portable-http`: 25 operations missing `target_runtime_behavior`. Explicit qualification remains in force.
- `portable-io-core`: 90 operations missing `haxe_semantic_oracle`. Explicit qualification remains in force.
- `portable-sqlite`: 1 operation missing `target_runtime_behavior`. Explicit qualification remains in force.
- `portable-sys-core`: 128 operations missing `target_runtime_behavior`. Explicit qualification remains in force.
- `portable-sys-core`: 6 operations missing `target_runtime_behavior`. Explicit qualification remains in force.
- `portable-net-tcp`: 39 operations missing `target_runtime_behavior`. Explicit qualification remains in force.
- `portable-net-udp`: 5 operations missing `target_runtime_behavior`. Explicit qualification remains in force.
- `portable-tls`: 41 operations missing `target_runtime_behavior`. Explicit qualification remains in force.

Explicit reviewed exclusions:

- `Sys#function:cpuTime` is classified by `public-experimental`: Process CPU time has no admitted implementation or compatibility promise.
- `Sys#function:putEnv` is classified by `public-experimental`: Concurrent process-environment mutation remains experimental because platform safety guarantees differ.

## Interpretation Rule

Do not strengthen release/support language from the compile/inventory section alone. Stronger claims require the targeted semantic/runtime section to move with it, or the surface must stay explicitly qualified as snapshot/smoke-only.

For the canonical `sys.Http` / `sys.ssl.*` / `sys.db.*` / platform-sensitive classification, read `docs/systems-environment-posture.md`.

