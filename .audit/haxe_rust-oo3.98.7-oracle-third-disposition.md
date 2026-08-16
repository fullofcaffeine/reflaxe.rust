# Oracle third-review disposition for `haxe.rust-oo3.98.7`

Reviewed request: `orq_20260816T100853Z_0836c281`
Reviewed commit: `416eaa3658260b828df9f6ec9ac00f23c18e5c48`
Oracle result: `CHANGES REQUESTED`

## Local conclusion before reconciliation

The checked policy closed its literal scope, membership, obligation, and semantic-case regressions. It still did not close the complete dataflow: package script bodies could replace runners, a checked membership could point to a deactivated contract, and a checked extra obligation could target an excluded operation where coverage ignored it.

## Disposition

1. **Retained — critical: adapters did not own executable commands.** All four evidence-related package scripts now have exact checked command bodies. Semantic evidence exposes and uses `--evidence-case <canonical-case>`, which rejects every competing selector before execution. No-op package-body mutations and a known case filtered to zero now fail.
2. **Retained — major: checked membership could point to an inactive contract.** Every membership contract must now appear in the checked contract requirement set and remain an active portable contract. Coverage roots come from checked type memberships rather than current manifest activation. The coordinated UDP deactivation mutation fails.
3. **Retained — major: an extra obligation could become inert on an excluded operation.** Every extra requirement must resolve to an operation on a checked portable type with an effective active portable contract. Coverage records consumption and rejects unmatched requirements. Moving `Thread.sendMessage`'s lifecycle obligation to excluded `Sys.putEnv` fails.

## Owner decision

Keep exact package command bodies in adapter code and expose canonical execution argument vectors in the generated evidence report. Keep the central JSON policy as the owner of reviewed scopes and requirements. Use checked type memberships as coverage roots after proving their contracts are active and proof-bearing.

## Verification

- No-op substitutions for all four package scripts fail adapter validation.
- `--evidence-case int64_parity --pattern '^$'` fails before selection.
- Deactivating `portable-net-udp` while retaining its membership fails.
- Moving an additional requirement to excluded `Sys.putEnv` fails.
- Focused public-compatibility, operation-coverage, deterministic generation, and drift checks pass.

The next exact corrective commit still requires Oracle review before closure.
