# Support-crate publication correction: Oracle review disposition

Reviewed revision: `d98b69643c0a99c8d72948def8a6505f7fd313e3`

Oracle request: `orq_20260823T201424Z_51d23f92`

Review decision: `CHANGES REQUESTED`

Prepared bundle SHA-256:
`772ac3b9afb914dadeff3808c1d3af7034ea587df428adf35dd27fc39e8f77e1`

Local processor: `gpt-5.6-sol` at `xhigh`

## Local baseline

Current `HEAD` is `ead1c4f5`. Its product source is unchanged from the reviewed
revision: the later commits update only the audit trail and the tracked Beads
export. The earlier correction still passes the complete local harness and the
unchanged `codex-hxrust` portable and Metal checks recorded in the audit trail.
Those broad passes do not exercise the two dependency namespaces identified by
this review.

The response was captured with valid GPT-5.6 Pro proof. Caf-oracle initially
mistook the returned input ZIP for a new response file. A later read-only
recovery matched it to the submitted bundle and completed the response record.

## Oracle claim matrix

### Support dependency identities: retained

`SupportCrateRequestPlanner` validates each registry dependency name, but it
rejects only an exact repeated string. It does not compare the Rust crate
identity, where Cargo changes `-` to `_`. The renderer can therefore write both
`foo-bar` and `foo_bar` into one support crate's dependency table.

The correction will sort the authored dependency names, insert them into one
normalized identity map for that support crate, and reject the second owner.
Forward and reverse warm-server regressions must produce the same diagnostic
and preserve the previously accepted compiler-owned output.

### Compiler-owned `hxrt` identity: retained

The compiler emits its fixed `hxrt` dependency separately from structured
application dependencies. The current root collision check contains support
crate names, but not the active compiler-owned runtime name. A structured
`@:rustCargo({name: "hxrt", ...})` declaration can therefore produce two root
manifest keys when the runtime is enabled.

The correction will build one root dependency identity map containing the
active compiler-owned runtime, structured application dependencies, and local
support crates. A runtime-enabled warm-server regression must reject the
conflict before output registration and retain the last accepted output.

### Shared support package grammar: retained as a low-severity correction

Support package names currently use only the narrower lowercase Rust-identifier
check. That check accepts leading or trailing underscores even though the
shared Cargo grammar rejects them. The narrow rule must refine the shared
grammar, not replace it.

### Evidence wording and helper documentation: retained

The warm-tree helper intentionally removes the volatile `id` and `wasCached`
fields from `_GeneratedFiles.json` before comparison. The proof is equality of
the stable compiler-owned tree, not literal byte equality for every manifest
field. Evidence text will use that exact claim.

The helper README still describes starting the installed package path. It must
describe the current private materialization. Cleanup documentation and tests
must distinguish ordinary successful cleanup from cleanup-system-call failure.

### Same-user replacement after private-copy validation: owner decision resolved

The repository's local-host boundary trusts other processes running as the
same operating-system user. It does not claim protection from a process that
can modify another process's owner-only temporary directory. Under that model,
copying descriptor-read bytes into a private `0700` directory closes the
original package-path replacement defect. The docs will state this limit;
descriptor-based process creation is not added in this task.

### Validation order before helper execution: retained

Cargo metadata collection currently follows support-source admission. The
compiler already has enough typed information to reject name conflicts first.
The correction will complete closed Cargo-name and opaque-input validation
before it locates or executes the native admission helper. This keeps invalid
requests out of the native boundary and does not change the admitted source
grammar.

## Integrated conclusion

The earlier correction closed the three original findings, but the complete
publication boundary is not yet approved. One normalized identity map must own
each generated Cargo dependency namespace. The root map includes compiler,
application, and local support dependencies. Each support manifest has its own
registry-dependency map.

The implementation remains bounded to name planning, validation order,
failure-preserving warm tests, and accurate documentation. It does not add
arbitrary Cargo text, build scripts, dependency resolution, new registries, or
same-user hostile-process protection.

## Verification and unresolved gaps

Contract-first tests first reproduced all retained findings. The corrected
support boundary passes 20 of 20 tests. The corrected runner passes 12 of 12
tests, including cleanup failure. Cargo metadata grammar and the diagnostic
contract also pass their focused checks.

The complete harness, the unchanged independent consumer check, fresh review,
and another exact-commit Oracle review remain required before the Bead can
close.
