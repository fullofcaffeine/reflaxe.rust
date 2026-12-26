# Review policy: who reviews a finished piece of work

This page tells an agent which reviewers a finished piece of work needs. The agent
decides with this page alone. It does not ask the owner.

The owner decided this on 2026-12-24: complex work gets two reviewers, Carbon and
Fable. Simpler work gets Fable alone.

- **Fable** is a Claude reviewer. It runs as a fresh subagent that reads the repository.
- **Carbon** is a Gemini reviewer. It runs in the Antigravity desktop client.
- The two are different models from different vendors. That is the reason to use both:
  one can catch a fault that the other one, and the author, read past.

A contributor without Caf can follow this page by hand. The Caf commands in
[How to ask](#how-to-ask) are a faster route to the same steps.

## Three things a review never is

1. A review is never the owner's approval. A reviewer accepts nothing, merges nothing,
   and grants no permission.
2. A review never replaces tests, the harness, or CI.
3. A Fable review never counts as a Carbon review, and neither counts as an Oracle
   review.

## What one unit of work is

A unit is the smallest piece of work that is ready to land or to close. Review a unit
once, when its tests pass. Do not review commit by commit.

- Normally one unit is one Beads task and its branch. Its range is every commit from the
  point where the branch left its base to the branch head: `BASE..HEAD`.
- For a stack of branches, each branch is one unit. Its base is the head of the branch
  below it, not `main`.
- Several small fixes on one branch are one unit. The riskiest commit sets the tier.
- A fix made because of a review belongs to the same unit. It is checked in the next
  round, not as a new unit.
- If a unit grows past about 1,500 changed authored lines, split it by subsystem before
  review. A reviewer reads a very large range badly.

"Authored lines" leaves out snapshot `intended*` trees, generated files, lock files, and
the Beads export.

## Choose the tier

Go down the list. Take the first tier that matches. When you cannot decide between two
tiers, take the stricter one. One exception for small fixes follows the Tier 2 list.

### Tier 0: no review

- A refresh of the Beads export only.
- A regenerated file whose source did not change in this unit.
- A rerun, or a commit that an earlier review of the same unit already covered.

### Tier 2: Carbon and Fable

The unit is complex when any line below is true.

A check can decide these. Look at the label and at `git diff --stat BASE..HEAD`:

| # | Trigger | How to check |
|---|---------|--------------|
| C1 | The task label is `thinking:high` or `thinking:xhigh`. | Beads label |
| C2 | Runtime or native helpers changed. | paths `runtime/hxrt/**`, `std/hxrt/**`, `std/rust/native/**` |
| C3 | Representation, ownership, or a saved compiler decision changed. | paths `src/reflaxe/rust/analyze/**`, `src/reflaxe/rust/facts/**`, `rust-representation-policy.json`, `rust-raw-authority-policy.json`, `rust-source-map-policy.json` |
| C4 | Incremental generation or a cache changed. | path `src/reflaxe/rust/incremental/**`, or a cache key or digest in the diff |
| C5 | Generated Rust changed for a snapshot case that this unit did not add. | `test/snapshot/**/intended*/**/*.rs` outside `hxrt/` |
| C6 | A public contract or manifest changed. | `docs/*-manifest.json`, `docs/*-contract.json`, `docs/portable-stdlib-allowlist.json`, `docs/stdlib-provenance-ledger.json`, `haxelib.json` |
| C7 | A release, CI, or hook rule changed. | `.github/workflows/**`, `scripts/release/**`, `scripts/hooks/**`, `scripts/ci/harness.sh`, `release-manifest.json`, `release.config.js`, `rust-toolchain-policy.json` |
| C8 | Security or `unsafe`. | the word `unsafe` on an added line, `scripts/security/**`, `scripts/lint/dynamic_allowlist.txt`, a new raw `__rust__` use |
| C9 | The unit is large or wide. | more than 400 changed authored lines, or three or more of these areas: compiler, runtime, std, CI and scripts, docs manifests |

These need judgment. Write one sentence that says why you answered yes or no:

| # | Trigger |
|---|---------|
| J1 | A mistake here would still compile and would give a wrong answer silently. Examples: evaluation order, aliasing, move or clone choice, null handling, equality, number and string behavior, exceptions, threads. |
| J2 | The unit adds or widens a public claim: "stable", "supported", "safe", a speed or memory number, or a parity statement in `README.md`, `docs/faq.md`, or another user-facing page. |
| J3 | The unit gives a measured reason for making compilation or generated programs slower. |
| J4 | An earlier round of this unit found a confirmed fault of severity `error`. The unit is complex from then on. |

#### A small fix stays simple

Most compiler fixes touch a path in C3 or carry the label in C1. That alone does not make a
small fix complex. A unit is Tier 1 when all of these are true:

- its only triggers are C1, C3, or C5;
- it changes at most 60 authored lines, tests not counted;
- a test in the unit failed before the fix and passes after it;
- you can answer no to J1 to J4 and say why in one sentence each.

A `thinking:xhigh` unit never uses this exception.

### Tier 1: Fable alone

Everything else. Typical cases:

- `thinking:low` or `thinking:medium` work with no trigger above;
- documentation that explains and makes no new claim;
- a mechanical rename, a moved file, a comment;
- a new test with no change to the code it tests;
- CI plumbing that changes no gate.

Record the tier and its reasons before you ask for the review. See [Record](#record).

## How the two reviewers work

- Ask both at the same time, with the same brief. Neither sees the other's report, and
  neither sees the author's conclusion.
- Do not send one reviewer's findings to the other. A second reviewer that reads the first
  report mostly agrees with it.
- The author, or the coordinating agent, checks every finding against the current source
  before acting on it. A finding is a claim, not a fact. Reproduce it, or find the line.
- Then write one disposition for each finding: `implement`, `defer`, `reject`, or
  `ask-better-question`, with the reason.

### When the reviewers disagree

- Evidence settles it, not a vote and not rank. A failing test, a reproduced wrong result,
  or a cited line of the Haxe or Rust contract wins.
- If one reviewer reports a fault and the other approves, check the fault. If it is real,
  the unit has a fault. One approval does not cancel it.
- If the check cannot settle it, write the smallest test that would. If that is not
  possible, treat the finding as open and do not land the claim it touches.
- A disagreement about what the product should do, and not about whether the code is
  correct, is an owner decision. Record it as a question with a recommended default, and
  continue with other work.

## What a reviewer receives

Give each reviewer exactly this, and nothing else:

1. The repository and the exact range: two full commit ids, `BASE..HEAD`.
2. The task id with its short title, and the task's acceptance text.
3. The claims to challenge, as plain statements. Example: "Portable field compound
   assignment reads the old value before it evaluates the right-hand side."
4. The tests that were run, as commands and results. Not an opinion about them.
5. The checklist in the next section.
6. The reply format below.

Leave out the author's reasoning, the author's view of the risk, the tier triggers that
matched, and any earlier review report.

### Checklist for the reviewer

- Would each test fail if the bug were present? Where does its expected answer come from?
- Which input compiles and gives a wrong answer?
- Is a negative case, an edge case, or a real boundary (generated Rust, Cargo, runtime)
  missing?
- Does the generated Rust match what a Rust programmer would write? Any new clone, lock,
  box, or runtime call?
- Is any claim in the docs or the commit message wider than what ran?
- Does the change break a rule in `AGENTS.md`?

### What a reviewer returns

```
Verdict: approved | changes requested | inconclusive  <full HEAD commit id>  by <model id>
Level: requested <level>, reported <level or unknown>
```

Then the findings, most serious first. Each finding has: a severity (`error`, `warning`,
or `info`), a file and line, what is wrong, how the reviewer knows, and the smallest
input or test that shows it. A reviewer that could not read something says so. It does
not guess.

## Rounds

One round is one pass over the unit by every reviewer of its tier. The work loop allows
at most 3 rounds for a unit. This page does not raise that limit.

- **Round 1** always happens for Tier 1 and Tier 2.
- **Round 2 is needed** when round 1 has a confirmed finding and the fix changes behavior,
  generated Rust, or a public claim. Send the new range, `OLD_HEAD..NEW_HEAD`, with the
  full unit range for context.
  - Fable always reads round 2.
  - Carbon reads round 2 when the unit is Tier 2, or when trigger J4 applies.
- **Round 2 is not needed** when every fix is mechanical: a rename, a comment, a typo, or a
  test that the reviewer asked for and that passes without a code change. Record that.
- **Round 3** is the last. If it still has a confirmed `error`, stop work on this unit. Do
  not land it. Record the state, then follow the Oracle rule below, or record a question
  for the owner. Take the next task.

## When Carbon cannot be reached

Work does not stop, and the record stays honest.

1. Ask Carbon anyway, so that the request is on record.
2. If no verdict arrives within the wait time, continue with Fable's review alone.
3. Record the gap in these exact words: `Carbon review: missing (REASON)`. Never write
   that the unit had a two-reviewer review.
4. Do not replace Carbon with a second Fable run, or with the author's own model, and call
   it the cross-model review. A second Fable run can be useful. It is still one model.
5. Leave the Carbon request open. When a verdict arrives later, check its findings as
   usual, even after the unit has landed. A confirmed fault becomes a new task.
6. These units wait for a real second reviewer before they land or close, because a
   mistake there is costly to undo: a unit that matches C7 (release, CI, hooks), a unit
   that matches C8 (security, `unsafe`), and a `thinking:xhigh` unit. Park that unit, record
   why, and take the next task.

## How this fits the Oracle rule

The Oracle rule in `AGENTS.md` ("Thinking Levels") is unchanged.

- Carbon and Fable are the ordinary review. Oracle is the escalation for `thinking:xhigh`
  work that is critical and stays hard, undefined, or non-convergent.
- Two approvals from Carbon and Fable do not remove an Oracle review that `AGENTS.md`
  requires. An Oracle review does not remove the Tier 2 review.
- The written second-pass design review that `AGENTS.md` asks for on `thinking:xhigh`
  work is satisfied by a Tier 2 review whose reports are recorded on the task.
- If Oracle is required and cannot be used, record `Oracle review: missing (REASON)` and
  park the closure of that task.

## Record

Record three things for every unit. Use Beads comments on the narrowest task. With Caf,
also write the notes shown.

1. **The tier choice**, before the review: the range, the tier, and each trigger that
   matched, with the one-sentence reasons for J1 to J4.
   `caf note --task ID --kind decision --text "Review tier 2 for BASE..HEAD: C2, J1 (...)" --no-follow-up "review requested"`
2. **Each report**, unchanged, one file per reviewer and round.
   `caf note --task ID --kind claim --evidence-file FILE --text "Fable round 1: changes requested, HEAD abc1234"`
3. **Each finding's disposition**, after you checked it.
   `caf note --task ID --kind decision --text "F2 implement: confirmed by test X" --follow-up ID`

A missing reviewer is recorded the same way, with the words from the section above.

The closing comment on the task states plainly which reviews happened: for example
"Reviewed by Fable and Carbon, 2 rounds" or "Reviewed by Fable. Carbon review: missing
(no Antigravity session was open)."

## How to ask

### Fable

In Claude Code, start a fresh subagent on the Fable model with the brief from
[What a reviewer receives](#what-a-reviewer-receives). It must not be a fork of the
author's session, because a fork carries the author's reasoning.

From another client, with Caf:

```
caf team review --to fable --commit HEAD_ID --task ID --summary-file BRIEF_FILE --wait
```

### Carbon

Carbon has no command-line client. An Antigravity session must be open on this
repository, with Caf connected, to receive the request.

```
caf team review --to carbon --commit HEAD_ID --task ID --summary-file BRIEF_FILE --wait --timeout 1800
```

- `BRIEF_FILE` is a path inside the repository. Put both commit ids of the range in it:
  `--commit` takes one commit.
- The command prints a correlation id. If the wait ends first, wait again without sending
  a second request: `caf team wait --corr CORR_ID --timeout 1800`.
- If the command says the request is queued for the peer, no Antigravity session has read
  it yet. That is the "cannot be reached" case above once the wait ends.

Without Caf: open the repository in Antigravity, choose the Gemini Carbon model, paste
the brief, and save the reply as the report.
