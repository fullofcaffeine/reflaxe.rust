# Support-crate publication: Oracle review disposition

Reviewed child: `d3e82ae621451c9b0d6500565c3ed8b78f03c99d`

Review decision: `CHANGES REQUESTED`

Review archive SHA-256:
`7f130c159e09d376166289586ccaeef089f47d0e047432177c740068ec12d191`

The initial caf-oracle response capture failed after ChatGPT completed the
review, so the requester supplied the complete reply in the working
conversation. After the capture defect was fixed, caf-oracle recovered the
same response with valid exact-model proof. This document records the local
correction decisions used to process that recovered review.

## Outcome

All three findings are retained.

### Cargo name grammar

The reviewed compiler accepted `rust_crate` as free text. It also used separate
rules for support crates and structured application dependencies. A crafted
value could change generated TOML instead of naming one package.

One shared grammar now owns generated Cargo package names. A valid name has 1
to 64 lowercase ASCII characters. It starts with a letter and ends with a
letter or digit. Its middle characters can also contain `-` and `_`.

The compiler validates `rust_crate`, structured dependency keys, and structured
`package` aliases before publication. Invalid `rust_crate` values use
`HXRS-CARGO-PACKAGE-NAME`.

### Executed helper identity

The reviewed runner validated an executable helper through an open file, but
it later started the original path. Another process could replace that path
between validation and process creation.

The runner now always copies the descriptor-read bytes into a private
directory. It creates the file exclusively, uses owner-only executable mode,
syncs it, and validates its size, mode, and digest again. It starts only the
private copy and removes the copy after every result.

The regression replaces the original executable pathname with a new sentinel
file after descriptor validation. It covers success, nonzero exit, signal,
timeout, and process-start failure. The sentinel must never run.

### Normalized dependency collisions

Cargo exposes dependency keys as Rust crate identifiers and changes `-` to
`_`. The reviewed compiler did not reject two structured application
dependencies such as `foo-bar` and `foo_bar`.

The compiler now builds one complete map of normalized structured dependency
identities. It sorts authored names first, reports both declaration owners, and
uses `HXRS-CARGO-CRATE-IDENTITY-CONFLICT`. The check runs before generated-file
registration. Warm forward-order and reverse-order regressions require the last
accepted stable file set and content digests to remain unchanged. The tree
comparison excludes two request-specific fields in `_GeneratedFiles.json`.

## Public documentation decision

The FAQ now states the normalized-name rejection because it affects authored
metadata. The README already links directly to the support-crate facility and
does not duplicate its detailed security rules, so it needs no text change.
