# Twenty-fifth Oracle review disposition: scan Cargo's physical ancestry

## Local baseline

- Reviewed request: `orq_20260817T053825Z_a1df1f86`
- Reviewed exact commit: `b4e3f579638e6777efd9dc107b73c842624e1993`
- Bundle SHA-256: `2d8e499d6022345680dd8543e305f1caa7d357e65299eacecea3830dcb6e06cc`
- Reviewed model: GPT-5.6 Pro, with valid model proof
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the fresh Cargo home, environment allowlist, reviewed-lock package set, and registry source paths closed ambient dependency replacement.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The twenty-fourth inherited Cargo-home and dependency-path override is closed. | Retained | Caller Cargo/source/flag overrides are removed, both Cargo commands share one fresh home and environment, and metadata package identities and source locations match the reviewed lock. |
| A symlinked caller `TMPDIR` can hide physical-ancestor Cargo configuration from the lexical parent scan. | Accepted | `TemporaryDirectory` can return a symlink-spelled path. `Path.parents` then checks logical ancestors while Cargo's current directory resolves beneath a different physical ancestor containing `.cargo/config.toml`. |
| A hidden Cargo `build.rustc-wrapper` can replace the root compiler input without changing metadata, the lock, generated sources, or dependency-source checks. | Accepted | The wrapper can delegate probes/dependencies, replace only the root input, and produce a transcript-forging executable in the external target directory. This is supported Cargo configuration inside the declared boundary. |
| Both temporary-root uses and the ancestry guard must resolve real paths before deriving or scanning inputs. | Accepted | Production and the focused control will use `Path(temporary).resolve(strict=True)`. The guard will independently resolve both generated and Cargo-home directories before it checks physical parents. |
| A symlinked-`TMPDIR` physical-ancestor wrapper configuration requires a failing-first regression. | Accepted | The focused Node contract will create a physical parent with `.cargo/config.toml`, a logical temporary-root symlink, and wrapper configuration, then require the production guard to fail before metadata or build. |

## Integrated conclusion

The medium finding is valid. Environment allowlisting does not help when Cargo discovers configuration through its working-directory ancestry. The existing guard owns that boundary but compares the wrong path identity. Canonicalizing once at temporary-root creation keeps all generated, Cargo-home, target, manifest, digest, executable, and working-directory paths physical. Resolving again inside the guard makes the invariant local and prevents future callers from restoring the gap.

## Verification and remaining gate

Implementation and verification remain pending. The correction must begin with the real symlinked-`TMPDIR` regression, retain the hostile Cargo-home/source/flag control, pass normal and hostile full generated builds, and pass `npm run hooks:check`. Another GPT-5.6 Pro review of the exact corrected commit remains required before Bead closure.
