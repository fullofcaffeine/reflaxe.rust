# Helper package build

- `build.js` owns the packaged binary and the generated compiler digest pin. Generate the pin from the built bytes before recording source-input provenance; never repair it during `--check`.
- Include build support modules in `sourceInputIdentity()`. After changing build inputs, run the package build and its independent verification: the final compiler pin must reproduce the exact packaged binary.
- The locator generator updates the repository's fixed declaration format. Match the declaration, not a comment containing the same name, and keep the focused digest regression in the package test.
- Vendored `file!()` and panic locations can embed checkout paths even in release binaries. Preserve the fixed rustc prefix mapping, reject checkout/home bytes before publishing, and compare independent checkout builds when changing reproducibility inputs. Normalize the mapping in provenance; never record the private source prefix.
