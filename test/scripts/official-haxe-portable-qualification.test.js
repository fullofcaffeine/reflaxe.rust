#!/usr/bin/env node

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const yaml = require('yaml')

const root = path.resolve(__dirname, '..', '..')
const checker = path.join(root, 'scripts', 'ci', 'official-haxe-portable-qualification.js')
const manifestPath = path.join(root, 'docs', 'official-haxe-portable-qualification.json')

function run(args) {
  return spawnSync(process.execPath, [checker, ...args], { cwd: root, encoding: 'utf8' })
}

function mutate(change) {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-official-qualification-'))
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
  change(manifest)
  const file = path.join(temp, 'manifest.json')
  fs.writeFileSync(file, `${JSON.stringify(manifest, null, 2)}\n`)
  return { temp, file }
}

const clean = run(['--check'])
assert.strictEqual(clean.status, 0, `${clean.stdout}${clean.stderr}`)
const cleanAgain = run(['--check'])
assert.strictEqual(cleanAgain.status, 0, `${cleanAgain.stdout}${cleanAgain.stderr}`)
assert.strictEqual(clean.stdout, cleanAgain.stdout, 'manifest validation output must be byte-identical')

for (const [change, expected] of [
  [(manifest) => { manifest.upstream.revision = 'main' }, /40-character lowercase revision/],
  [(manifest) => { manifest.scope.pop() }, /exactly common, unitstd, and issues/],
  [(manifest) => { manifest.scope[0].sha256 = '0'.repeat(64) }, /reviewed digest/],
  [(manifest) => { manifest.scope[0].observedLevel = 'assumed' }, /compile or runtime/],
  [(manifest) => { manifest.scope.find((entry) => entry.category === 'common').observedLevel = 'runtime' }, /common.observedLevel must be compile/],
  [(manifest) => { manifest.scope.find((entry) => entry.category === 'unitstd').observedLevel = 'compile' }, /unitstd.observedLevel must be runtime/],
  [(manifest) => { manifest.claimBoundary.surface = 'runtime' }, /portable-compiler only/],
  [(manifest) => { manifest.deviations = [] }, /reviewed deviations/]
]) {
  const fixture = mutate(change)
  try {
    const result = run(['--check', '--manifest', fixture.file])
    assert.notStrictEqual(result.status, 0, `${result.stdout}${result.stderr}`)
    assert.match(`${result.stdout}${result.stderr}`, expected)
  } finally {
    fs.rmSync(fixture.temp, { recursive: true, force: true })
  }
}

const injected = run(['--self-test-failure'])
assert.notStrictEqual(injected.status, 0)
assert.match(`${injected.stdout}${injected.stderr}`, /deliberate harness failure/)

const workflow = fs.readFileSync(path.join(root, '.github', 'workflows', 'ci.yml'), 'utf8')
assert.match(workflow, /test:official-haxe-portable/)
assert.match(workflow, /official-haxe-portable-qualification/)
const workflowDocument = yaml.parse(workflow)
const qualificationUpload = Object.values(workflowDocument.jobs)
  .flatMap((job) => job.steps || [])
  .find((step) => step.name === 'Upload official Haxe portable qualification')
assert.ok(qualificationUpload, 'qualification upload step must exist')
assert.strictEqual(qualificationUpload.with['include-hidden-files'], true)

console.log('[official-haxe-portable-qualification-test] contract mutations passed')
