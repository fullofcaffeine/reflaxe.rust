# Oracle review disposition: haxe_rust-p6hs.12 tenth pass

## Finding disposition

1. **Exact Node handoff — closed.** The protected path passed direct, hostile-PATH, clean-environment, stdin, archive, installation, and scanner checks.
2. **Lockfile evidence omission — accepted and corrected.** The repository lockfile already contains exact `yaml` 2.9.0. The Oracle source packager excludes lockfiles, so the next request attaches an exact renamed lockfile as external evidence.
3. **Clean installation proof — added.** A new empty directory received the candidate `package.json` and `package-lock.json`. `npm ci --ignore-scripts --no-audit --no-fund` installed 306 packages. The installed YAML version was 2.9.0. Both focused policy and installer tests passed using that clean dependency tree.

## Evidence limits

The local clean-install host used Node 24.18.1 and reported the repository's expected engine warning because CI requires Node 22.14.x. Lock consistency, exact YAML resolution, and the two focused tests still passed. The protected Node 22 handoff was independently validated by Oracle in the tenth pass.

## Conclusion

No implementation defect remained. The exact candidate lockfile and clean-install log are attached to the next review outside the source packager's lockfile exclusion.
