# Support-crate publication final review: Oracle disposition

Reviewed revision: `a1b704afaba64e7577e75c8871cddeaf2bdbbd23`

Oracle request: `orq_20260824T042652Z_374d5015`

Review decision: `CHANGES REQUESTED`

Prepared bundle SHA-256:
`053973c75774076f38bc56626fd97972dea34fd894569a8372338e47acda692c`

Local processor: `gpt-5.6-sol` at `xhigh`

## Local baseline

Current `HEAD` is `348e665d`. Product source is unchanged from the reviewed
revision. The later commit records that the first response capture stopped
before completion. Caf-oracle issue 22 corrected that recovery defect, and the
same confirmed request now contains a complete response with valid GPT-5.6 Pro
proof.

The namespace correction at `7dd5447a` still has complete focused, repository,
and independent-consumer evidence. That evidence does not exercise a registry
package whose declared Rust library name differs from its Cargo package name.

## Oracle claim matrix

### Registry package and Rust crate identities: retained

`CargoNameGrammar.crateIdentity` derives the checked Rust name by replacing
hyphens with underscores. The root and support namespace maps compare that
derived name. However, `SupportCrateManifestRenderer` emits the authored package
name as the dependency key, and `CargoMetaRegistry` emits an explicit `package`
selector only when the author supplied one.

Cargo packages can declare a library name that differs from the package name.
For example, a package key derived from `md-5` does not prove that rustc exposes
`md_5`. The current check can therefore accept two distinct package spellings
whose libraries enter one Rust crate namespace under the same name.

The correction must make the checked key authoritative. For every generated
registry dependency participating in support publication, the emitted Cargo
dependency key will be the validated normalized Rust identity and the entry
will contain `package = "<authored package>"`. The same rule applies to the
application root and generated support manifests.

### Optional authored crate key: deferred

The current safety correction does not need a new public metadata field. The
compiler can deterministically own the normalized key. An optional authored
alias can be considered later as a separate API and compatibility decision.

### Prior namespace and helper corrections: retained as complete

Oracle found no further medium-or-higher defect in validation order, warm-state
reset, conditional `hxrt`, local support packages, immutable publication,
failure preservation, or private-helper cleanup. The namespace-level source
position remains a low-severity diagnostic improvement and is not part of this
security correction.

## Integrated conclusion

The support-crate publication Bead remains open. The earlier complete namespace
maps compare an approximation that Cargo emission does not always enforce.
Registry dependencies must carry both the authored package selector and the
exact compiler-owned crate key, and generated manifests must render both facts.

The implementation remains limited to generated dependency planning, rendering,
focused failure-sensitive tests, and synchronized documentation. It does not
add arbitrary manifests, new dependency sources, build scripts, or an authored
crate-alias API.

## Verification and unresolved gaps

Contract-first tests must first reproduce the package/library-name mismatch for
both the application root and a support manifest. They must prove the generated
keys and explicit package selectors, successful independent imports, retained
true-collision rejection, order-independent diagnostics, and warm-output
preservation.

After implementation, rerun the focused support boundary, Cargo checks, strict
Clippy, the complete repository harness, the unchanged independent consumer,
fresh review, and a new exact-commit Oracle review. The current response is not
approval and cannot close the Bead.
