# CI configuration generation

Approved write-job trigger configuration is owned by `writeJobs.triggerConfig`
in `.github/ci-supply-chain-policy.json`. Update that source, then run
`npm run ci:sync-triggers`; do not independently edit its generated workflow
values. Preserve the separate permission, condition, dependency, and exclusive
trigger checks in the supply-chain validator.

The trigger generator rewrites only the `on` mapping of an unindented block-root
workflow. It must reject unsupported YAML layouts before writing any file.
When changing source-range rewrites, test both semantic preservation and exact
surrounding bytes, repeated generation, drift rejection, conflicting approvals,
and unsupported layouts with unchanged inputs.
