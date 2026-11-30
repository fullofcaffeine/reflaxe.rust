const assert = require('node:assert/strict')
const { execFileSync, spawnSync } = require('node:child_process')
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

// Direct Python entry points must stay clean without the shell harness setting.
for (const script of ['check-thread-event-loop-lifecycle.py', 'check-native-lock-reentrancy.py']) {
  const fixture = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-direct-python-'))
  try {
    for (const file of [script, 'python_tool_commands.py']) {
      fs.copyFileSync(path.join(root, 'scripts', 'ci', file), path.join(fixture, file))
    }
    const environment = { ...process.env }
    delete environment.PYTHONDONTWRITEBYTECODE
    delete environment.PYTHONPYCACHEPREFIX
    execFileSync('python3', ['-c', 'import runpy, sys; runpy.run_path(sys.argv[1], run_name="contract_import")', script], {
      cwd: fixture, env: environment, stdio: 'pipe'
    })
    assert.deepStrictEqual(fs.readdirSync(fixture).sort(), [script, 'python_tool_commands.py'].sort(),
      `${script} must not leave imported bytecode among package inputs`)
  } finally {
    fs.rmSync(fixture, { recursive: true, force: true })
  }
}

// Exercise the real runner in a disposable repository with tool stubs. These
// assertions distinguish an executed case from a successful empty selection.
const snapshotFixture = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-snapshot-selection-'))
try {
  for (const directory of ['test/snapshot', 'scripts/ci', 'bin']) {
    fs.mkdirSync(path.join(snapshotFixture, directory), { recursive: true })
  }
  for (const file of ['test/run-snapshots.sh', 'scripts/ci/timed-command.sh']) {
    fs.copyFileSync(path.join(root, file), path.join(snapshotFixture, file))
  }
  const stub = path.join(snapshotFixture, 'bin', 'haxe')
  fs.writeFileSync(stub, '#!/bin/sh\nprintf "compiled:%s\\n" "$1"\nexit "${STUB_HAXE_STATUS:-0}"\n', { mode: 0o755 })
  fs.writeFileSync(path.join(snapshotFixture, 'bin', 'cargo'), '#!/bin/sh\nexit 0\n', { mode: 0o755 })
  const run = (args, status = '0') => spawnSync('bash', ['test/run-snapshots.sh', ...args], {
    cwd: snapshotFixture,
    env: { ...process.env, HAXE_BIN: stub, PATH: `${path.join(snapshotFixture, 'bin')}${path.delimiter}${process.env.PATH}`, STUB_HAXE_STATUS: status },
    encoding: 'utf8'
  })
  for (const args of [[], ['--case', 'missing'], ['--case'], ['--case', ''], ['--case', '--update']]) {
    const result = run(args)
    assert.equal(result.status, 2, `empty/invalid selection must fail: ${JSON.stringify(args)}\n${result.stderr}`)
    assert.doesNotMatch(result.stdout, /compiled:/)
  }
  const caseDir = path.join(snapshotFixture, 'test', 'snapshot', 'selected')
  fs.mkdirSync(caseDir)
  assert.equal(run(['--case', 'selected']).status, 2, 'a directory without compile files is not a runnable case')
  fs.writeFileSync(path.join(caseDir, 'compile.metal.hxml'), '-main Main\n')
  let result = run(['--case', 'selected', '--no-diff'])
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /compiled:compile\.metal\.hxml/)
  result = run(['--case', 'missing', '--no-diff'])
  assert.equal(result.status, 2, 'an unknown case must not fall back to existing cases')
  assert.doesNotMatch(result.stdout, /compiled:/)
  fs.writeFileSync(path.join(caseDir, 'compile.hxml'), '-main Main\n')
  result = run(['--no-diff'])
  assert.equal(result.status, 0, result.stderr)
  assert.match(result.stdout, /compiled:compile\.hxml/)
  assert.match(result.stdout, /compiled:compile\.metal\.hxml/)
  assert.equal(run(['--case', 'selected', '--no-diff'], '7').status, 1, 'compile failures must still fail the runner')

  // Refreshing generated files must not erase the independent runtime oracle
  // when runtime execution is skipped or fails.
  fs.rmSync(path.join(caseDir, 'compile.metal.hxml'))
  fs.writeFileSync(stub, '#!/bin/sh\nfor argument do case "$argument" in rust_output=*) output=${argument#rust_output=};; esac; done\nmkdir -p "$output"\nprintf "crate\\n" > "$output/Cargo.toml"\n', { mode: 0o755 })
  fs.writeFileSync(path.join(snapshotFixture, 'bin', 'cargo'), '#!/bin/sh\nif [ "$1" = run ]; then printf "observed\\n"; exit "${STUB_HAXE_STATUS:-0}"; fi\n', { mode: 0o755 })
  const intended = path.join(caseDir, 'intended')
  fs.mkdirSync(intended)
  const stdout = path.join(intended, 'stdout.txt')
  fs.writeFileSync(stdout, 'independent expectation\n')
  fs.writeFileSync(path.join(intended, 'obsolete.rs'), 'old generated file\n')
  assert.equal(run(['--case', 'selected', '--update', '--no-diff']).status, 0)
  assert.equal(fs.readFileSync(stdout, 'utf8'), 'independent expectation\n', 'skipped runtime must preserve stdout expectation')
  assert.equal(fs.existsSync(path.join(intended, 'obsolete.rs')), false, 'refresh must still remove obsolete generated files')
  assert.equal(run(['--case', 'selected', '--update'], '7').status, 1)
  assert.equal(fs.readFileSync(stdout, 'utf8'), 'independent expectation\n', 'failed runtime must preserve stdout expectation')
  result = run(['--case', 'selected', '--update'])
  assert.equal(result.status, 0, result.stderr)
  assert.equal(fs.readFileSync(stdout, 'utf8'), 'observed\n', 'successful explicit update replaces stdout expectation')
} finally {
  fs.rmSync(snapshotFixture, { recursive: true, force: true })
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
  Number(timeout[1]) >= 90,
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
  Number(conformancePolicyTimeout[1]) >= 90,
  `conformance and policy timeout must cover the observed full-suite runtime; found ${conformancePolicyTimeout[1]} minutes`
)
assert.match(
  conformancePolicy,
  /HARNESS_STAGES="conformance policy" HARNESS_CLEAN_OUTPUTS=1 HARNESS_CLEAN_CACHE=1 bash scripts\/ci\/harness\.sh/,
  'conformance and policy harness must retain its reviewed cold execution contract'
)

// A stage that is a shell function must fail when any of its steps fails, not only its last step.
// Bash ignores `set -e` inside a function called as an `if` condition, so a stage runner that
// tests the function directly would skip a failed example build and report success.
function shellFunction(name) {
  const match = harness.match(new RegExp(`^${name}\\(\\) \\{\\n[\\s\\S]*?^\\}$`, 'm'))
  assert(match, `harness.sh must define ${name}`)
  return match[0]
}
const stageProbe = spawnSync('bash', ['-c', [
  'set -euo pipefail',
  'stage_timings_file="$(mktemp)"',
  shellFunction('record_stage_timing'),
  shellFunction('run_stage'),
  'failing_first_step() { false; echo "later step ran"; }',
  // Call run_stage as a plain statement, as the harness does; the subshell only captures its status.
  'set +e',
  '(',
  '  run_stage "probe" failing_first_step',
  ')',
  'status=$?',
  'set -e',
  'rm -f "$stage_timings_file"',
  'echo "stage status=$status"'
].join('\n')], { encoding: 'utf8' })
assert.equal(stageProbe.status, 0, stageProbe.stderr)
assert.doesNotMatch(stageProbe.stdout, /later step ran/, 'a stage must stop at its first failing step')
assert.match(stageProbe.stdout, /stage status=1$/m, 'a stage whose first step fails must report failure')
// A subshell cannot restore errexit when run_stage, or a group function that calls it, is an `if`, `||`,
// or `&&` operand. run_stage must detect that context and stop the harness instead of hiding failures.
const ignoredContextProbe = spawnSync('bash', ['-c', [
  'set -euo pipefail',
  'stage_timings_file="$(mktemp)"',
  'trap \'rm -f "$stage_timings_file"\' EXIT',
  shellFunction('record_stage_timing'),
  shellFunction('run_stage'),
  'failing_first_step() { false; echo "later step ran"; }',
  'probe_group() { run_stage "probe" failing_first_step; }',
  'probe_group || true',
  'echo "harness continued"'
].join('\n')], { encoding: 'utf8' })
assert.equal(ignoredContextProbe.status, 2, 'run_stage must stop the harness when Bash ignores set -e')
assert.doesNotMatch(ignoredContextProbe.stdout, /later step ran|harness continued/)
assert.match(ignoredContextProbe.stderr, /runs where Bash ignores set -e/)

console.log('[ci-harness-workflow-test] OK')
