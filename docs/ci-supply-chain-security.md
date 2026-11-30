# CI Supply-Chain Security

Reviewed workflow source must use approved GitHub Action commits. A policy error fails local checks, CI checks, and the normal release dependency.

The Gitleaks installer also compares downloaded bytes with an approved SHA-256 value before extraction or execution.

These controls do not repair a broken CI system. They make normal builds and releases more predictable and safer.

## Why This Policy Exists

A GitHub Actions job can read source code and use the permissions of its `GITHUB_TOKEN`. A release job can also publish repository content.

An action tag such as `actions/checkout@v5` is a movable name. Its owner can change the commit that the tag selects.

An exact commit identifies one version of the action code:

```yaml
- uses: actions/checkout@93cb6efe18208431cddfb8368fd83d5badbf9bfd # v5.0.1
```

The comment gives the readable release version. The 40-character commit is the value that GitHub runs.

A downloaded binary has a similar risk. A versioned URL selects a named file, but the URL alone does not prove the file contents.

The repository stores an approved SHA-256 value for each downloaded CI tool. The installer stops before extraction if the downloaded bytes differ.

## Security Contract

The policy has four parts:

1. Every external action in `.github/workflows/` must use a full 40-character commit SHA.
2. `.github/ci-supply-chain-policy.json` records each approved action commit and readable version.
3. The Gitleaks installer reads its version, file name, and SHA-256 value from the same policy.
4. Local and CI guards fail when they find unapproved action commits or changed download bytes.

The policy rejects local `./` actions. These actions run from the mutable runner workspace and are not bound to the workflow commit.

Container actions require a separate digest policy. The current workflows do not use container actions.

## Files That Own the Policy

| File | Purpose |
| --- | --- |
| `.github/ci-supply-chain-policy.json` | Records the approved actions and downloaded-tool bytes. |
| `scripts/ci/ci-supply-chain-policy.js` | Parses every workflow and checks actions, triggers, permissions, and Gitleaks wiring. |
| `scripts/security/install-gitleaks.sh` | Downloads, checks, extracts, and installs Gitleaks in that order. |
| `scripts/security/install-and-run-gitleaks.sh` | Installs the accepted binary and immediately runs the repository scan. |
| `test/scripts/ci-supply-chain-policy.test.js` | Proves that mutable and unapproved action references fail. |
| `test/scripts/install-gitleaks.test.js` | Proves that changed archive bytes fail before installation. |

Workflow files cannot import action references from JSON. For this reason, the guard compares parsed workflow values with the policy.

The Gitleaks installer can read the JSON directly. Therefore, the workflow does not repeat its version or checksum.

The policy also stores a SHA-256 value for the complete security-job execution contract. This value covers workflow run defaults, the ordered steps, runner, environment, timeout, and inherited workflow environment. Job permissions have a separate exact policy.

The same policy stores hashes for the small scan closure: the guard, wrapper, installer, scanner, and `.gitleaks.toml` rules. The rules explicitly extend the pinned Gitleaks defaults. The workflow starts the guard with the exact Node executable from `setup-node` and a small clean environment. The guard reads and checks the protected bytes once. It gives the same script bytes to Bash through standard input and writes the verified rules to a private temporary file. Before it scans the repository, the pinned binary must detect a generated fake GitHub token with those exact rules. The scanner receives that exact file path, so it does not reopen mutable rules from the repository after verification. No GitHub step or repository test runs between the check and the scan. The protected shell also removes `BASH_ENV` and `ENV` before Bash starts.

The reviewed allowlist excludes only one exact SHA-256 evidence phrase, the two TLS fixture files that intentionally contain disposable private keys, Cargo checksums for seven exact upstream source filenames, and three exact generated Linux/Windows constant shapes. It does not exclude the vendor directory. Add no broader path or rule exclusion without a failing detector canary and an explanation here.

After an intentional security-job change, calculate the new value with:

```bash
node scripts/ci/ci-supply-chain-policy.js --print-gitleaks-execution-sha256
```

Review the complete security-job diff before you replace `gitleaksWiring.executionSha256`. Then run the mutation tests. Do not update the digest only to make the guard pass.

## Permissions and Pull Requests From Forks

The policy gives `contents: read` at the workflow level. It records every job that has explicit permissions.

The normal release job receives `contents: write`. It runs only for a push to `main` after its required jobs pass.

The `writeJobs` entries in `.github/ci-supply-chain-policy.json` own approved trigger
configuration. After reviewing a scheduling change, edit `triggerConfig` there and run
`npm run ci:sync-triggers`. The generator updates the workflow `on` mapping while
preserving other triggers and all job content. Conflicting approvals fail before any
file is written. Unsupported indented or inline root mappings also fail without writes.
`npm run guard:ci-triggers` compares regenerated workflow bytes in
local checks and CI; mutation tests also prove repeatability and drift rejection.
The supply-chain guard still independently checks write permissions, release conditions,
required jobs, and exclusive triggers. Generation does not approve a release.

The repair job is a separate approved exception. A maintainer starts it with the `release-repair` repository dispatch event and one existing immutable release tag. GitHub loads a `repository_dispatch` workflow from the default branch, so a different branch cannot replace the reviewed write-capable workflow.

For example, a maintainer can request repair with GitHub CLI:

```bash
gh api repos/OWNER/REPOSITORY/dispatches --method POST --input - <<'JSON'
{"event_type":"release-repair","client_payload":{"tag":"v0.82.0"}}
JSON
```

Repository write access is still release authority. Protect that access and review the default-branch workflow before dispatch.

The pull-request workflow does not publish a release. GitHub does not pass repository secrets to ordinary pull requests from forks.

The guard rejects `pull_request_target` in all supported YAML forms. That event can combine trusted credentials with untrusted pull-request input.

Action pins do not replace small job permissions. Both controls are necessary because a pinned action still receives the permissions of its job.

## Check the Policy

Run these commands after a workflow or downloaded CI tool changes:

```bash
npm run guard:ci-supply-chain
npm run test:ci-supply-chain-policy
npm run test:install-gitleaks
npm run guard:security-wiring
```

The checksum test runs on supported development platforms. Linux x64 also tests extraction, installation, and binary version reporting.

## Update a GitHub Action

Use this procedure for each action update:

1. Select an upstream release.
2. Read its release notes and important code changes.
3. Resolve the release tag to its full commit SHA from the official action repository.
4. Update the commit and version in `.github/ci-supply-chain-policy.json`.
5. Replace every workflow reference with the same commit.
6. Keep the readable version comment after the commit.
7. Run the policy checks.
8. Review the complete workflow diff before merge.

For example, this command reads one tag from the official Checkout repository:

```bash
git ls-remote https://github.com/actions/checkout.git refs/tags/v5.0.1
```

Do not copy a commit from an unrelated website. Make sure that the result comes from the official action repository.

An automated dependency updater can propose pin changes. A reviewer must still examine the release and workflow diff.

## Update a Downloaded Tool

Use this procedure for a Gitleaks update:

1. Select an official Gitleaks release.
2. Download the Linux x64 archive from the official release.
3. Get the published checksum through a separate reviewed release file or trusted release record.
4. Calculate the archive SHA-256 value locally.
5. Make sure that the two checksum values are equal.
6. Update the version, file name, and checksum in `.github/ci-supply-chain-policy.json`.
7. Run the installer and policy checks.
8. Review the release notes before merge.

Example checksum commands:

```bash
sha256sum gitleaks_VERSION_linux_x64.tar.gz
# macOS alternative
shasum -a 256 gitleaks_VERSION_linux_x64.tar.gz
```

Do not download an archive and its checksum from the same untrusted mirror. An attacker can replace both files.

The installer also runs `gitleaks version` after extraction. The reported version must equal the approved version.

The installer reads the downloaded archive once. It calculates SHA-256 from that retained byte buffer and sends the same buffer to `tar` through standard input. This prevents a changed pathname from replacing the archive between verification and extraction.

In protected CI, the guard passes its own exact Node executable to the installer. The installer does not resolve a different Node version from `PATH`. The installer test exercises this stdin-based mode with the same small environment.

## Adopt This Pattern in Another Repository

Another repository can use this design without copying project-specific release rules:

1. Copy the JSON schema and remove actions that the repository does not use.
2. Add every external action that the repository uses.
3. Copy the action guard and its YAML dependency. Change only repository-specific paths if necessary.
4. Add the guard to local checks and required CI checks.
5. Use one installer for each directly downloaded executable.
6. Store each version and checksum in one reviewed policy file.
7. Test both accepted bytes and changed bytes.
8. Give every workflow and job the smallest necessary permissions.
9. Keep release credentials unavailable to pull requests from forks.
10. Enable GitHub's full-SHA action policy when the organization supports it.

If the other repository uses the complete security-job digest, copy the digest-print command too. Keep permissions in their separate policy so each security fact has one owner.

Do not copy the approved commits without review. Each repository must decide which action release it trusts.

## Limits

A commit pin proves which action code GitHub selects. It does not prove that the selected code is safe.

A SHA-256 match proves that downloaded bytes equal the approved bytes. It does not prove that the publisher is trustworthy.

Repository review establishes trust in each approved version. Small token permissions limit the result if approved code still contains a defect.

Signed release attestations can add stronger publisher evidence. This repository currently uses reviewed official releases and stored SHA-256 values.

The repository guard runs after GitHub starts a workflow. It cannot stop an earlier or parallel action in the same run.

The guard blocks the normal release dependency when it finds a problem. GitHub host policy supplies dispatch-time full-SHA enforcement for actions when enabled. The checked-in guard also covers reusable workflow references.

## External References

- [GitHub: Protecting against security threats](https://docs.github.com/en/code-security/tutorials/secure-your-organization/protect-against-threats) explains full-SHA action pins and small token permissions.
- [GitHub: Managing Actions settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository) explains organization and repository enforcement.
- [OpenSSF Scorecard: Pinned Dependencies](https://github.com/ossf/scorecard/blob/main/docs/checks.md#pinned-dependencies) explains the open-source supply-chain check.
