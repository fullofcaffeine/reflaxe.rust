const assert = require('node:assert/strict')
const { execFileSync } = require('node:child_process')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const root = path.resolve(__dirname, '..', '..')
const workflow = fs.readFileSync(path.join(root, '.github', 'workflows', 'ci.yml'), 'utf8')
const harness = fs.readFileSync(path.join(root, 'scripts', 'ci', 'harness.sh'), 'utf8')

assert.match(
  harness,
  /^export PYTHONDONTWRITEBYTECODE=1$/m,
  'the harness must prevent its Python stages from creating package-input bytecode'
)

const pythonFixture = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-python-bytecode-'))
try {
  fs.copyFileSync(
    path.join(root, 'scripts', 'ci', 'python_tool_commands.py'),
    path.join(pythonFixture, 'python_tool_commands.py')
  )
  const environment = { ...process.env, PYTHONDONTWRITEBYTECODE: '1' }
  delete environment.PYTHONPYCACHEPREFIX
  execFileSync('python3', ['-c', 'import python_tool_commands'], {
    cwd: pythonFixture,
    env: environment,
    stdio: 'pipe'
  })
  assert.deepStrictEqual(
    fs.readdirSync(pythonFixture).sort(),
    ['python_tool_commands.py'],
    'the harness bytecode setting must prevent the reproduced Python import artifact'
  )
} finally {
  fs.rmSync(pythonFixture, { recursive: true, force: true })
}

function jobBody(jobId, nextJobId) {
  const start = workflow.indexOf(`  ${jobId}:\n`)
  const end = workflow.indexOf(`  ${nextJobId}:\n`, start + 1)

  assert.notEqual(start, -1, `CI workflow must define ${jobId}`)
  assert.notEqual(end, -1, `CI workflow must define ${nextJobId} after ${jobId}`)
  return workflow.slice(start, end)
}

const snapshots = jobBody('harness-snapshots', 'harness-conformance-policy')
const timeout = snapshots.match(/^    timeout-minutes: (\d+)$/m)

assert(timeout, 'snapshot harness job must have an explicit timeout')
assert(
  Number(timeout[1]) >= 60,
  `snapshot harness timeout must cover the observed full-suite runtime; found ${timeout[1]} minutes`
)
assert.match(
  snapshots,
  /HARNESS_STAGES=snapshots HARNESS_SNAPSHOT_JOBS=6 HARNESS_CLEAN_OUTPUTS=1 HARNESS_CLEAN_CACHE=1 bash scripts\/ci\/harness\.sh/,
  'snapshot harness must retain the reviewed parallel, cold-output execution contract'
)

const conformancePolicy = jobBody('harness-conformance-policy', 'harness-examples')
const conformancePolicyTimeout = conformancePolicy.match(/^    timeout-minutes: (\d+)$/m)

assert(conformancePolicyTimeout, 'conformance and policy harness job must have an explicit timeout')
assert(
  Number(conformancePolicyTimeout[1]) >= 75,
  `conformance and policy timeout must cover the observed full-suite runtime; found ${conformancePolicyTimeout[1]} minutes`
)
assert.match(
  conformancePolicy,
  /HARNESS_STAGES="conformance policy" HARNESS_CLEAN_OUTPUTS=1 HARNESS_CLEAN_CACHE=1 bash scripts\/ci\/harness\.sh/,
  'conformance and policy harness must retain its reviewed cold execution contract'
)

console.log('[ci-harness-workflow-test] OK')
