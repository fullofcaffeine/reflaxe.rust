# Sixth Oracle review disposition: exact stream error constructors

## Local baseline

- Reviewed request: `orq_20260816T123901Z_0bb5ed52`
- Reviewed exact commit: `29d6c8442446e5bd0e54ce62f6b6a82c2a390189`
- Bundle SHA-256: `0a18db7d766583483c8d1dae93b8deacc6c7c134fc057a8676bdceb187476bfd`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that direct command vectors, injective getenv evidence, narrow catch regions, and deterministic missing-command setup closed the previous findings.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| Catching every `haxe.io.Error` lets a wrong constructor satisfy evidence intended for native `Error.Custom`. | Retained | A mutation that rejects a valid full-length `writeBytes` can throw `OutsideBounds` before reaching the descriptor. The fixture now reports `io_custom` only for `Error.Custom(_)` and `wrong_io_error` for every other `Error`; the checker requires the exact `io_custom` marker. |
| `Eof` must remain distinct for stdin. | Retained | The stdin fixture still catches `Eof` first and reports `eof`. Only the following `Error` branch uses the constructor classifier. |
| Direct command vectors close npm lifecycle sidecars. | Retained | Fixed proof commands still execute `node` or `python3` directly, without package-manager lifecycle composition. |
| The getenv observer distinguishes missing from present values. | Retained | The strict observer still requires `missing`; a present target value prints `present:<value>` and fails. |
| Receiver and argument hoisting, the absolute missing executable, public-call reachability, POSIX scope, active-target symmetry, and flush narrowing remain correct. | Retained | The correction is limited to stream error classification and its structural and runtime expectations. The earlier controls remain unchanged. |
| Runner hashes or another inventory are unnecessary. | Retained | No runner identity or evidence-command surface changed in this correction. |

## Integrated conclusion

The medium finding was reproduced and accepted. Portable stream evidence now proves the documented native `Error.Custom` constructor instead of accepting any value from the broader `haxe.io.Error` enum. This closes the concrete `OutsideBounds` impersonation while preserving `Eof` as a separate stdin result.

## Verification and remaining gap

The contract-first structural test failed before implementation because the fixture had no `Error.Custom`-specific branch. After the correction, the structural contract and the direct portable Sys subprocess matrix passed.

The complete staged-tree `npm run hooks:check` gate passed, including compatibility, evidence,
release, watcher, developer-workflow, and cleanup stages. Another exact corrected-commit Oracle
review remains required before Bead closure.
