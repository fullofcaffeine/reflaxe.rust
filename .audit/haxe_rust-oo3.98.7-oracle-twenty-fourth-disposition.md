# Twenty-fourth Oracle review disposition: isolate Cargo dependency sources

## Local baseline

- Reviewed request: `orq_20260817T045024Z_50793724`
- Reviewed exact commit: `3fabeab6ece10a9a621989f41ca49209b8ff8784`
- Bundle SHA-256: `7f94686749c76b0d16267c67de8ae8993e59a571fc9cbac721d4063a4c93f2db`
- Reviewed model: GPT-5.6 Pro, with valid model proof
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the complete generated-tree digest closed the same-path adapter bypass and every local Cargo input.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The twenty-third same-path target-adapter finding is closed. | Retained | Exact adapter bytes, the generated root call site, generated adapter, and complete copied runtime all participate in independently anchored hashes. |
| The attached 59-file generated crate has the expected canonical digest and covers every local generated input. | Retained | The immutable bundle inventory contains all 59 files, including the reviewed lock, and reproduces `d8449c87d33970da6cde8a19f26b21123feb40d29e2f165dd9164659cd3e7526`. |
| Ambient Cargo configuration can replace a registry dependency outside the generated envelope while preserving the reviewed lock graph. | Accepted | The runner inherits `CARGO_HOME` and other Cargo environment variables. Cargo path overrides can therefore compile same-name/version dependency code whose early runtime hook emits an accepted transcript before `Main` dispatch. |
| A fresh Cargo home and identical sanitized environment are required for metadata and build. | Accepted | The correction will discard caller Cargo/source/build overrides, establish a new empty Cargo home beside the generated and target directories, reject ancestor Cargo configuration, and pass the same explicit environment to both commands. |
| The complete metadata package set must match the reviewed lock, with only the generated root and `hxrt` allowed as path packages. | Accepted | Root and runtime manifests will require exact generated paths and exact workspace root. Every other resolved package must match the reviewed lock's name, version, registry source, and fresh Cargo-home registry source location. |
| A caller `CARGO_HOME/config.toml` path override needs a contract-first negative case. | Accepted | A focused isolation mode will receive an adversarial Cargo home/config plus Cargo/Rust override variables and must prove the production sanitizer discards them before any Cargo command. The full runner will then pass under the same hostile caller environment. |

## Integrated conclusion

The medium finding is valid. `--locked` binds resolution facts but does not disable Cargo's supported source-replacement configuration. A dependency can execute before the generated `Main` dispatch, so the exact subprocess transcript does not rescue an ambient-source bypass. The generated-tree digest remains necessary and should be retained. The missing layer is a Cargo execution-source closure: fresh configuration/cache state, a minimal explicit environment, exact workspace identity, and complete metadata-to-reviewed-lock comparison.

## Verification and remaining gate

Implementation and verification remain pending. The correction must begin with the hostile caller `CARGO_HOME` contract, then pass focused isolation mutations, the full generated Rust runtime matrix under that hostile environment, repeatability, and `npm run hooks:check`. Another GPT-5.6 Pro review of the exact corrected commit remains required before Bead closure.
