#!/usr/bin/env node

const assert = require('assert')
const fs = require('fs')
const os = require('os')
const path = require('path')
const { spawnSync } = require('child_process')

const repoRoot = path.resolve(__dirname, '..', '..')
const observer = path.join(repoRoot, 'scripts', 'ci', 'affected-test-observer.js')
const workflow = fs.readFileSync(path.join(repoRoot, '.github', 'workflows', 'ci.yml'), 'utf8')

function run(args) {
  return spawnSync(process.execPath, [observer, ...args], { cwd: repoRoot, encoding: 'utf8' })
}

function reportFor(paths, results) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-affected-tests-'))
  try {
    const changed = path.join(root, 'changed.txt')
    const output = path.join(root, 'report.json')
    fs.writeFileSync(changed, `${paths.join('\n')}\n`)
    const args = ['--changed-files', changed, '--output', output]
    if (results) {
      const resultPath = path.join(root, 'results.json')
      fs.writeFileSync(resultPath, `${JSON.stringify(results)}\n`)
      args.push('--results', resultPath)
    }
    const runResult = run(args)
    assert.strictEqual(runResult.status, 0, `${runResult.stdout}${runResult.stderr}`)
    return { bytes: fs.readFileSync(output, 'utf8'), value: JSON.parse(fs.readFileSync(output, 'utf8')) }
  } finally {
    fs.rmSync(root, { recursive: true, force: true })
  }
}

const known = reportFor(['runtime/hxrt/src/lib.rs', '.beads/issues.jsonl', '.audit/decision.tsv'])
assert.deepStrictEqual(known.value.selection.surfaceIds, ['runtime'])
assert.match(known.value.selection.explanations[0].reason, /Runtime storage/)
assert.strictEqual(known.value.policy.selectionEffect, 'none')
assert.strictEqual(known.value.comparison.resultData, 'unavailable')
assert.ok(known.value.comparison.selectedOwnerCount < known.value.comparison.fullOwnerCount)
assert.ok(known.value.comparison.ownerRatio > 0 && known.value.comparison.ownerRatio < 1)
assert.strictEqual(known.value.selection.sentinels.length, 2)
assert.ok(known.value.selection.explanations.some((entry) => entry.path === '.beads/issues.jsonl' && entry.surfaces.length === 0))

const unknown = reportFor(['new-product-area/contract.hx'])
assert.strictEqual(unknown.value.selection.fallbackUsed, true)
assert.strictEqual(unknown.value.selection.surfaceIds.length, 6)
assert.strictEqual(unknown.value.comparison.ownerRatio, 1)
assert.match(unknown.value.selection.explanations[0].reason, /Unknown path/)

const compared = reportFor(['runtime/hxrt/src/lib.rs'], {
  full: { durationMs: 1000, failedCommands: [], surfaceDurationsMs: { runtime: 700 } },
  selected: { durationMs: 200, failedCommands: ['npm run test:hxref-lifecycle'], surfaceDurationsMs: { runtime: 200 } }
})
assert.strictEqual(compared.value.comparison.resultData, 'supplied')
assert.strictEqual(compared.value.comparison.selectedDurationMs, 200)
assert.strictEqual(compared.value.comparison.fullDurationMs, 1000)
assert.strictEqual(compared.value.comparison.failureYield, 1)
const runtimeMetric = compared.value.metrics.find((row) => row.surfaceId === 'runtime')
assert.ok(runtimeMetric.uniqueOwnerRatio > 0)
assert.strictEqual(runtimeMetric.failureYield, 1)
assert.strictEqual(runtimeMetric.selectedTimingMs, 200)
assert.strictEqual(runtimeMetric.fullTimingMs, 700)
assert.deepStrictEqual(compared.value.policy.currentQuarantines, [])
assert.strictEqual(compared.value.policy.productTestRetries, 'disabled')

const first = reportFor(['src/reflaxe/rust/RustCompiler.hx']).bytes
const second = reportFor(['src/reflaxe/rust/RustCompiler.hx']).bytes
assert.strictEqual(first, second)

assert.match(workflow, /affected-test-observation:\n[\s\S]*Affected-test observation \(report only\)/)
assert.match(workflow, /node scripts\/ci\/affected-test-observer\.js/)
assert.match(workflow, /npm run test:affected-test-observer/)

console.log('[affected-test-observer] report-only contract passed')
