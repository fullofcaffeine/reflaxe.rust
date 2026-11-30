'use strict'
const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')
const YAML = require('yaml')
const script = path.resolve(__dirname, '../../scripts/ci/generate-approved-triggers.js')
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'approved-triggers-'))
try {
  const workflow = path.join(root, '.github/workflows/ci.yml')
  const policy = path.join(root, '.github/ci-supply-chain-policy.json')
  fs.mkdirSync(path.dirname(workflow), { recursive: true })
  const body = '\n# Preserve this job exactly.\njobs:\n  release:\n    if: github.ref == \'refs/heads/main\'\n    permissions: { contents: write }\n'
  fs.writeFileSync(workflow, 'name: fixture\non:\n  push: {}\n  pull_request: {}\n  workflow_dispatch: {}\n' + body)
  const approvals = { writeJobs: { '.github/workflows/ci.yml#release': { trigger: 'push', triggerConfig: { branches: ['main'] } } } }
  fs.writeFileSync(policy, JSON.stringify(approvals))
  const run = (...args) => spawnSync(process.execPath, [script, '--root', root, ...args], { encoding: 'utf8' })
  let result = run('--check')
  assert.equal(result.status, 1)
  assert.match(result.stderr, /generated trigger configuration is stale/)
  result = run()
  assert.equal(result.status, 0, result.stderr)
  const first = fs.readFileSync(workflow, 'utf8')
  assert(first.endsWith(body), 'unrelated job bytes must remain exact')
  assert(first.startsWith('name: fixture\n'))
  assert.deepEqual(YAML.parse(first).on, { push: { branches: ['main'] }, pull_request: {}, workflow_dispatch: {} })
  assert.equal(run().status, 0)
  assert.equal(fs.readFileSync(workflow, 'utf8'), first, 'second generation must be byte-identical')
  assert.equal(run('--check').status, 0)
  fs.writeFileSync(workflow, first.replace('main\n', 'other\n'))
  assert.equal(run('--check').status, 1, 'manual trigger mutation must fail')
  approvals.writeJobs['.github/workflows/ci.yml#other'] = { trigger: 'push', triggerConfig: {} }
  fs.writeFileSync(policy, JSON.stringify(approvals))
  const beforeConflict = fs.readFileSync(workflow, 'utf8')
  result = run()
  assert.equal(result.status, 1)
  assert.match(result.stderr, /conflicting approvals/)
  assert.equal(fs.readFileSync(workflow, 'utf8'), beforeConflict, 'conflict must not write')
  delete approvals.writeJobs['.github/workflows/ci.yml#other']
  fs.writeFileSync(policy, JSON.stringify(approvals))
  for (const unsupported of [
    '  name: CI\n  on:\n    push: {}\n  jobs: {}\n',
    '{name: CI, on: {push: {}}, jobs: {}}\n'
  ]) {
    fs.writeFileSync(workflow, unsupported)
    result = run()
    assert.equal(result.status, 1, 'unsupported root layout must fail closed')
    assert.match(result.stderr, /unindented block mapping/)
    assert.equal(fs.readFileSync(workflow, 'utf8'), unsupported, 'unsupported layout must not be rewritten')
  }
  console.log('Approved trigger generation: scheduling, repeatability, drift and conflict checks passed.')
} finally {
  fs.rmSync(root, { recursive: true, force: true })
}
