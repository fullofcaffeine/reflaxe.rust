# Twenty-third Oracle review disposition: bind the generated executable envelope

## Local baseline

- Reviewed request: `orq_20260817T040559Z_c9821d6a`
- Reviewed exact commit: `9f95a72a50609cf35e8bc2b182fd1f381a41d1a9`
- Bundle SHA-256: `168deac78dc6928e010f38629ff960728af79f69222bbc6d13bf3add5b2d5bfd`
- Reviewed model: GPT-5.6 Pro, with valid model proof
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout matched the reviewed commit. The provisional local conclusion was that the runner bound the launcher, reviewed runtime bytes, generated runtime bytes, and Cargo package resolution well enough for approval.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The twenty-second launcher-origin finding is closed. | Retained | The launcher builder is inside the independently whole-file-hashed runner and invokes the repository Lix shim through Node. |
| The twenty-second runtime-package-origin finding is closed. | Retained | Independent hashes bind local and generated `sys.rs`, and Cargo metadata binds the generated root package to the expected generated `hxrt` package. |
| Cargo package membership does not prove that a credited public operation reaches its reviewed runtime implementation. | Accepted | The target `Sys.hx` module is selected by path but not bytes, while Cargo metadata permits `hxrt` to remain used by other operations. A same-path direct `String` throw in `Sys.setCwd` can therefore preserve the accepted transcript without running `hxrt::sys::set_cwd`. |
| The complete generated executable inputs need one canonical digest, checked before build and again before subprocess credit. | Accepted | The correction will bind relative paths and exact bytes for the generated root manifest and Rust sources plus the complete generated `hxrt` package, reject symlinks and unexpected executable inputs, and keep Cargo metadata as a secondary diagnostic. |
| The same-path direct-throw adapter mutation must fail before runtime credit. | Accepted | A contract-first mutation will replace the operative `Sys.setCwd` adapter body, generate the crate, and require the generated-envelope digest check to reject it. |
| The external-launcher mutation is not causally representative because the later local definition overrides the inserted import. | Accepted as low-risk test cleanup | The correction will rebind the launcher after its local definition so the mutation would change execution if the whole-runner envelope did not reject it. |

## Integrated conclusion

The medium finding is valid and remains inside the declared trust boundary. The compiler can honestly select a production adapter at the expected path while that adapter bypasses one credited runtime operation. Package presence and exact runtime bytes do not close that per-operation gap. The smallest complete correction is a deterministic digest of every executable input in the generated crate, independently anchored in both the runner and JavaScript contract and checked immediately before build and subprocess execution.

## Verification and remaining gate

The current checkout and cited source paths reproduce the claimed gap. Implementation and verification remain pending. The correction must start with the direct-throw mutation, then pass the focused JavaScript contract, the direct Haxe/Cargo/runtime runner, and the complete repository hooks. A new GPT-5.6 Pro review of the exact corrected commit remains required before Bead closure.
