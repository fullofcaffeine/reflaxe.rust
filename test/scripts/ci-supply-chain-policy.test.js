const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const crypto = require('node:crypto')
const { spawnSync } = require('node:child_process')
const YAML = require('yaml')

const root = path.resolve(__dirname, '..', '..')
const guard = path.join(root, 'scripts', 'ci', 'ci-supply-chain-policy.js')
const guardSource = fs.readFileSync(guard, 'utf8')
const repositoryPolicy = JSON.parse(fs.readFileSync(path.join(root, '.github', 'ci-supply-chain-policy.json'), 'utf8'))
const gitleaksConfigSource = fs.readFileSync(path.join(root, '.gitleaks.toml'), 'utf8')

assert.match(guardSource, /input: protectedBuffers\['scripts\/security\/install-gitleaks\.sh'\]/, 'installer execution must consume the verified in-memory bytes')
assert.match(guardSource, /input: protectedBuffers\['scripts\/security\/run-gitleaks\.sh'\]/, 'scanner execution must consume the verified in-memory bytes')
assert.match(repositoryPolicy.gitleaksWiring.protectedFiles['.gitleaks.toml'] || '', /^[0-9a-f]{64}$/, 'the Gitleaks rules must be part of the protected scan closure')
assert.match(guardSource, /protectedBuffers\['\.gitleaks\.toml'\]/, 'protected CI must consume the verified Gitleaks rules')
assert.match(guardSource, /GITLEAKS_CONFIG_PATH:/, 'protected CI must direct the scanner to the retained Gitleaks rules')
assert.match(gitleaksConfigSource, /\[extend\]\s+useDefault\s*=\s*true/, 'the reviewed config must enable the pinned scanner default rules')
assert.match(guardSource, /runGitleaksDetectorCanary/, 'protected CI must prove that the pinned scanner and reviewed config detect a known secret')
assert(!guardSource.includes("path.join(root, 'scripts/security/install-and-run-gitleaks.sh')"), 'the protected runtime must not reopen the wrapper pathname')

const scannerFixtureRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-gitleaks-config-'))
const scannerBin = path.join(scannerFixtureRoot, 'bin')
const scannerConfig = path.join(scannerFixtureRoot, 'approved.toml')
const scannerCapture = path.join(scannerFixtureRoot, 'arguments.txt')
fs.mkdirSync(scannerBin)
fs.writeFileSync(scannerConfig, '[allowlist]\npaths = []\n')
fs.writeFileSync(path.join(scannerBin, 'gitleaks'), `#!/bin/sh
if [ "\${1:-}" = "--help" ]; then
  printf 'detect\\n'
else
  printf '%s\\n' "$@" > "$GITLEAKS_CAPTURE"
fi
`)
fs.chmodSync(path.join(scannerBin, 'gitleaks'), 0o755)
const scannerResult = spawnSync('/bin/bash', [path.join(root, 'scripts', 'security', 'run-gitleaks.sh')], {
  cwd: root,
  encoding: 'utf8',
  env: {
    ...process.env,
    PATH: `${scannerBin}:${process.env.PATH}`,
    GITLEAKS_CAPTURE: scannerCapture,
    GITLEAKS_CONFIG_PATH: scannerConfig
  }
})
assert.equal(scannerResult.status, 0, scannerResult.stderr)
assert.match(fs.readFileSync(scannerCapture, 'utf8'), new RegExp(`--config\\n${scannerConfig.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\n`))
const missingScannerConfigResult = spawnSync('/bin/bash', [path.join(root, 'scripts', 'security', 'run-gitleaks.sh')], {
  cwd: root,
  encoding: 'utf8',
  env: {
    ...process.env,
    PATH: `${scannerBin}:${process.env.PATH}`,
    GITLEAKS_CAPTURE: scannerCapture,
    GITLEAKS_CONFIG_PATH: path.join(scannerFixtureRoot, 'missing.toml')
  }
})
assert.notEqual(missingScannerConfigResult.status, 0)
assert.match(missingScannerConfigResult.stderr, /approved config does not exist/)

function runGuard(targetRoot) {
  return spawnSync(process.execPath, [guard, '--root', targetRoot], {
    cwd: root,
    encoding: 'utf8'
  })
}

function fixture(workflow, policy, fileName = 'ci.yml') {
  const fixtureRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-supply-chain-'))
  fs.mkdirSync(path.join(fixtureRoot, '.github', 'workflows'), { recursive: true })
  fs.mkdirSync(path.join(fixtureRoot, '.github'), { recursive: true })
  fs.writeFileSync(path.join(fixtureRoot, '.github', 'workflows', fileName), workflow)
  const fixturePolicy = JSON.parse(JSON.stringify(policy))
  const wiring = fixturePolicy.gitleaksWiring
  if (wiring) {
    const protectedRelative = 'scripts/security/protected.sh'
    const protectedBytes = 'protected\n'
    const configRelative = '.gitleaks.toml'
    const configBytes = '[allowlist]\npaths = []\n'
    fs.mkdirSync(path.join(fixtureRoot, 'scripts', 'security'), { recursive: true })
    fs.writeFileSync(path.join(fixtureRoot, protectedRelative), protectedBytes)
    fs.writeFileSync(path.join(fixtureRoot, configRelative), configBytes)
    wiring.protectedFiles = {
      [configRelative]: crypto.createHash('sha256').update(configBytes).digest('hex'),
      [protectedRelative]: crypto.createHash('sha256').update(protectedBytes).digest('hex')
    }
    try {
      const parsed = YAML.parse(workflow)
      const job = parsed.jobs && parsed.jobs[wiring.job]
      if (job) {
        const { permissions, ...jobExecution } = job
        wiring.executionSha256 = digest({ workflowDefaults: parsed.defaults ?? null, workflowEnv: parsed.env ?? null, job: jobExecution })
      } else if (!wiring.executionSha256) {
        wiring.executionSha256 = '0'.repeat(64)
      }
    } catch {
      // Invalid workflow fixtures must reach the production parser unchanged.
    }
  }
  fs.writeFileSync(
    path.join(fixtureRoot, '.github', 'ci-supply-chain-policy.json'),
    `${JSON.stringify(fixturePolicy, null, 2)}\n`
  )
  return fixtureRoot
}

function stable(value) {
  if (Array.isArray(value)) return value.map(stable)
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stable(value[key])]))
  }
  return value
}

function digest(value) {
  return crypto.createHash('sha256').update(JSON.stringify(stable(value))).digest('hex')
}

const approvedSha = '93cb6efe18208431cddfb8368fd83d5badbf9bfd'
const protectedStep = {
  name: 'Install verified Gitleaks and scan all history',
  run: 'bash scripts/security/install-and-run-gitleaks.sh',
  shell: '/usr/bin/env -u BASH_ENV -u ENV /usr/bin/bash --noprofile --norc -euo pipefail {0}',
  'working-directory': '${{ github.workspace }}'
}
const protectedStepYaml = `      - name: ${protectedStep.name}\n        run: ${protectedStep.run}\n        shell: ${protectedStep.shell}\n        working-directory: \${{ github.workspace }}\n`
const policy = {
  schemaVersion: 1,
  actions: {
    'actions/checkout': { version: 'v5.0.1', commit: approvedSha }
  },
  downloads: {
    gitleaks: {
      version: '8.21.2',
      artifacts: {
        linux_x64: {
          file: 'gitleaks_8.21.2_linux_x64.tar.gz',
          sha256: '5bc41815076e6ed6ef8fbecc9d9b75bcae31f39029ceb55da08086315316e3ba'
        }
      }
    }
  },
  workflowPermissions: {
    '.github/workflows/ci.yml': {
      topLevel: { contents: 'read' },
      jobs: {}
    }
  },
  gitleaksWiring: {
    workflow: '.github/workflows/ci.yml',
    job: 'test',
    step: protectedStep,
    executionSha256: '0'.repeat(64),
    protectedFiles: { placeholder: '0'.repeat(64) }
  },
  writeJobs: {}
}

function workflow(body, event = 'push') {
  return `name: fixture\non: ${event}\npermissions:\n  contents: read\njobs:\n  test:\n    steps:\n${body}${protectedStepYaml}`
}

const pinned = fixture(
  workflow(`      - uses: actions/checkout@${approvedSha} # v5.0.1\n`),
  policy
)
const pinnedResult = runGuard(pinned)
assert.equal(pinnedResult.status, 0, pinnedResult.stderr)

const mutable = fixture(
  workflow('      - uses: actions/checkout@v5\n'),
  policy
)
const mutableResult = runGuard(mutable)
assert.notEqual(mutableResult.status, 0)
assert.match(mutableResult.stderr, /full 40-character commit SHA/)

const unapproved = fixture(
  workflow('      - uses: actions/checkout@1111111111111111111111111111111111111111\n'),
  policy
)
const unapprovedResult = runGuard(unapproved)
assert.notEqual(unapprovedResult.status, 0)
assert.match(unapprovedResult.stderr, /does not match the approved commit/)

const localAction = fixture(
  workflow('      - uses: ./.github/actions/setup\n'),
  policy
)
const localResult = runGuard(localAction)
assert.notEqual(localResult.status, 0)
assert.match(localResult.stderr, /mutable workspace action/)

const containerTag = fixture(
  workflow('      - uses: docker://alpine:latest\n'),
  policy
)
const containerResult = runGuard(containerTag)
assert.notEqual(containerResult.status, 0)
assert.match(containerResult.stderr, /container actions require a reviewed digest policy/)

const pullRequestTarget = fixture(
  workflow(`      - uses: actions/checkout@${approvedSha}\n`, 'pull_request_target'),
  policy
)
const pullRequestTargetResult = runGuard(pullRequestTarget)
assert.notEqual(pullRequestTargetResult.status, 0)
assert.match(pullRequestTargetResult.stderr, /pull_request_target is not allowed/)

const broadPermissions = fixture(
  `name: fixture\non: push\npermissions:\n  contents: write\njobs:\n  test:\n    steps:\n      - uses: actions/checkout@${approvedSha}\n`,
  policy
)
const broadPermissionsResult = runGuard(broadPermissions)
assert.notEqual(broadPermissionsResult.status, 0)
assert.match(broadPermissionsResult.stderr, /top-level permissions do not match/)

const flowAction = fixture(
  workflow('      - { uses: actions/checkout@v5 }\n'),
  policy
)
const flowActionResult = runGuard(flowAction)
assert.notEqual(flowActionResult.status, 0)
assert.match(flowActionResult.stderr, /full 40-character commit SHA/)

const quotedActionKey = fixture(
  workflow("      - 'uses': actions/checkout@v5\n"),
  policy
)
const quotedActionResult = runGuard(quotedActionKey)
assert.notEqual(quotedActionResult.status, 0)
assert.match(quotedActionResult.stderr, /full 40-character commit SHA/)

const flowTrigger = fixture(
  workflow(`      - uses: actions/checkout@${approvedSha}\n`, '[pull_request_target]'),
  policy
)
const flowTriggerResult = runGuard(flowTrigger)
assert.notEqual(flowTriggerResult.status, 0)
assert.match(flowTriggerResult.stderr, /pull_request_target is not allowed/)

const quotedTrigger = fixture(
  `name: fixture\non:\n  'pull_request_target': {}\npermissions:\n  contents: read\njobs:\n  test:\n    steps:\n      - uses: actions/checkout@${approvedSha}\n`,
  policy
)
const quotedTriggerResult = runGuard(quotedTrigger)
assert.notEqual(quotedTriggerResult.status, 0)
assert.match(quotedTriggerResult.stderr, /pull_request_target is not allowed/)

const duplicateKey = fixture(
  `name: fixture\non: push\npermissions:\n  contents: read\npermissions:\n  contents: read\njobs:\n  test:\n    steps:\n      - uses: actions/checkout@${approvedSha}\n`,
  policy
)
const duplicateKeyResult = runGuard(duplicateKey)
assert.notEqual(duplicateKeyResult.status, 0)
assert.match(duplicateKeyResult.stderr, /invalid or ambiguous YAML/)

const mergeKey = fixture(
  `name: fixture\non: push\npermissions: &base\n  contents: read\njobs:\n  test:\n    permissions:\n      <<: *base\n    steps:\n      - uses: actions/checkout@${approvedSha}\n`,
  policy
)
const mergeKeyResult = runGuard(mergeKey)
assert.notEqual(mergeKeyResult.status, 0)
assert.match(mergeKeyResult.stderr, /YAML merge keys are not allowed/)

const yamlPolicy = JSON.parse(JSON.stringify(policy))
yamlPolicy.workflowPermissions['.github/workflows/ci.yaml'] = yamlPolicy.workflowPermissions['.github/workflows/ci.yml']
delete yamlPolicy.workflowPermissions['.github/workflows/ci.yml']
yamlPolicy.gitleaksWiring.workflow = '.github/workflows/ci.yaml'
const yamlWorkflow = fixture(
  workflow(`      - uses: actions/checkout@${approvedSha}\n`),
  yamlPolicy,
  'ci.yaml'
)
const yamlWorkflowResult = runGuard(yamlWorkflow)
assert.equal(yamlWorkflowResult.status, 0, yamlWorkflowResult.stderr)

const reusableWorkflow = fixture(
  'name: fixture\non: push\npermissions:\n  contents: read\njobs:\n  test:\n    uses: actions/checkout@v5\n',
  policy
)
const reusableWorkflowResult = runGuard(reusableWorkflow)
assert.notEqual(reusableWorkflowResult.status, 0)
assert.match(reusableWorkflowResult.stderr, /full 40-character commit SHA/)

const jobWritePolicy = JSON.parse(JSON.stringify(policy))
jobWritePolicy.workflowPermissions['.github/workflows/ci.yml'].jobs.test = { contents: 'read' }
const jobWrite = fixture(
  `name: fixture\non: pull_request\npermissions:\n  contents: read\njobs:\n  test:\n    permissions:\n      contents: write\n    steps:\n      - uses: actions/checkout@${approvedSha}\n`,
  jobWritePolicy
)
const jobWriteResult = runGuard(jobWrite)
assert.notEqual(jobWriteResult.status, 0)
assert.match(jobWriteResult.stderr, /jobs\.test\.permissions do not match/)

const wiringPolicy = JSON.parse(JSON.stringify(policy))
wiringPolicy.gitleaksWiring = {
  workflow: '.github/workflows/ci.yml',
  job: 'security',
  step: protectedStep,
  executionSha256: '0'.repeat(64),
  protectedFiles: { placeholder: '0'.repeat(64) }
}
wiringPolicy.workflowPermissions['.github/workflows/ci.yml'].jobs.security = { contents: 'read' }
const commentOnlyWiring = fixture(
  `name: fixture\non: push\npermissions:\n  contents: read\njobs:\n  security:\n    permissions:\n      contents: read\n    steps:\n      - run: |\n          # bash scripts/security/install-and-run-gitleaks.sh\n          curl -fsSL https://github.com/gitleaks/gitleaks/releases/download/v1/file.tar.gz\n`,
  wiringPolicy
)
const commentOnlyWiringResult = runGuard(commentOnlyWiring)
assert.notEqual(commentOnlyWiringResult.status, 0)
assert.match(commentOnlyWiringResult.stderr, /bypasses the approved Gitleaks installer|exact Gitleaks install-and-scan step/)

const missingScan = fixture(
  `name: fixture\non: push\npermissions:\n  contents: read\njobs:\n  security:\n    permissions:\n      contents: read\n    steps:\n      - run: |\n          # bash scripts/security/install-and-run-gitleaks.sh\n          true\n`,
  wiringPolicy
)
const missingScanResult = runGuard(missingScan)
assert.notEqual(missingScanResult.status, 0)
assert.match(missingScanResult.stderr, /exact Gitleaks install-and-scan step/)

const missingWiringPolicy = JSON.parse(JSON.stringify(policy))
delete missingWiringPolicy.gitleaksWiring
const missingWiring = fixture(workflow(`      - uses: actions/checkout@${approvedSha}\n`), missingWiringPolicy)
const missingWiringResult = runGuard(missingWiring)
assert.notEqual(missingWiringResult.status, 0)
assert.match(missingWiringResult.stderr, /must define an exact gitleaksWiring/)

const retargetedWiringPolicy = JSON.parse(JSON.stringify(policy))
retargetedWiringPolicy.gitleaksWiring.workflow = '.github/workflows/missing.yml'
const retargetedWiring = fixture(workflow(`      - uses: actions/checkout@${approvedSha}\n`), retargetedWiringPolicy)
const retargetedWiringResult = runGuard(retargetedWiring)
assert.notEqual(retargetedWiringResult.status, 0)
assert.match(retargetedWiringResult.stderr, /must name an existing workflow/)

const continueOnError = fixture(
  `name: fixture\non: push\npermissions:\n  contents: read\njobs:\n  security:\n    permissions:\n      contents: read\n    steps:\n${protectedStepYaml}        continue-on-error: true\n`,
  wiringPolicy
)
const continueOnErrorResult = runGuard(continueOnError)
assert.notEqual(continueOnErrorResult.status, 0)
assert.match(continueOnErrorResult.stderr, /does not match the exact protected Gitleaks step/)

for (const mutation of [
  '        if: ${{ false }}\n',
  '        shell: /usr/bin/true {0}\n',
  '        working-directory: /tmp\n'
]) {
  const mutatedStep = mutation.includes('shell:')
    ? protectedStepYaml.replace(/        shell:.*\n/, mutation)
    : mutation.includes('working-directory:')
      ? protectedStepYaml.replace(/        working-directory:.*\n/, mutation)
      : `${protectedStepYaml}${mutation}`
  const mutatedWiring = fixture(
    `name: fixture\non: push\npermissions:\n  contents: read\njobs:\n  security:\n    permissions:\n      contents: read\n    steps:\n${mutatedStep}`,
    wiringPolicy
  )
  const result = runGuard(mutatedWiring)
  assert.notEqual(result.status, 0)
  assert.match(result.stderr, /does not match the exact protected Gitleaks step/)
}

for (const jobControl of [
  '    continue-on-error: true\n',
  '    defaults:\n      run:\n        shell: /usr/bin/true {0}\n'
]) {
  const jobMutation = fixture(
    `name: fixture\non: push\npermissions:\n  contents: read\njobs:\n  security:\n${jobControl}    permissions:\n      contents: read\n    steps:\n${protectedStepYaml}`,
    wiringPolicy
  )
  const result = runGuard(jobMutation)
  assert.notEqual(result.status, 0)
  assert.match(result.stderr, /must not set continue-on-error|must not set defaults/)
}

const writeTriggerPolicy = JSON.parse(JSON.stringify(policy))
writeTriggerPolicy.workflowPermissions['.github/workflows/ci.yml'].jobs.publish = { contents: 'write' }
writeTriggerPolicy.writeJobs['.github/workflows/ci.yml#publish'] = {
  trigger: 'push', triggerConfig: {}, exclusiveTrigger: true, condition: null, needs: []
}
const extraWriteTrigger = fixture(
  `name: fixture\non: [push, workflow_dispatch]\npermissions:\n  contents: read\njobs:\n  publish:\n    permissions:\n      contents: write\n    steps: []\n  test:\n    steps:\n      - run: bash scripts/security/install-and-run-gitleaks.sh\n`,
  writeTriggerPolicy
)
const extraWriteTriggerResult = runGuard(extraWriteTrigger)
assert.notEqual(extraWriteTriggerResult.status, 0)
assert.match(extraWriteTriggerResult.stderr, /must use only the push trigger/)

const duplicatePolicyRoot = fixture(workflow(`      - uses: actions/checkout@${approvedSha}\n`), policy)
const duplicatePolicyPath = path.join(duplicatePolicyRoot, '.github', 'ci-supply-chain-policy.json')
const duplicatePolicySource = fs.readFileSync(duplicatePolicyPath, 'utf8')
fs.writeFileSync(duplicatePolicyPath, duplicatePolicySource.replace(
  '"schemaVersion": 1,',
  '"schemaVersion": 1,\n  "schemaVersion": 1,'
))
const duplicatePolicyResult = runGuard(duplicatePolicyRoot)
assert.notEqual(duplicatePolicyResult.status, 0)
assert.match(duplicatePolicyResult.stderr, /duplicate or invalid keys/)

for (const field of ['actions', 'downloads', 'workflowPermissions', 'writeJobs']) {
  const duplicateFieldRoot = fixture(workflow(`      - uses: actions/checkout@${approvedSha}\n`), policy)
  const duplicateFieldPath = path.join(duplicateFieldRoot, '.github', 'ci-supply-chain-policy.json')
  const source = fs.readFileSync(duplicateFieldPath, 'utf8')
  fs.writeFileSync(duplicateFieldPath, source.replace(`"${field}": {`, `"${field}": {},\n  "${field}": {`))
  const result = runGuard(duplicateFieldRoot)
  assert.notEqual(result.status, 0, `duplicate ${field} key must fail`)
  assert.match(result.stderr, /duplicate or invalid keys/)
}

const approvedSecurityWorkflow = `name: fixture\non: push\nenv:\n  SAFE_VALUE: fixed\npermissions:\n  contents: read\njobs:\n  security:\n    permissions:\n      contents: read\n    steps:\n      - run: npm run guard:ci-supply-chain\n${protectedStepYaml}`

const replacedWrapperRoot = fixture(approvedSecurityWorkflow, wiringPolicy)
const replacedWrapperPath = path.join(replacedWrapperRoot, '.github', 'workflows', 'ci.yml')
fs.writeFileSync(replacedWrapperPath, approvedSecurityWorkflow.replace(
  protectedStepYaml,
  `      - run: printf 'exit 0\\n' > scripts/security/install-and-run-gitleaks.sh\n${protectedStepYaml}`
))
const replacedWrapperResult = runGuard(replacedWrapperRoot)
assert.notEqual(replacedWrapperResult.status, 0)
assert.match(replacedWrapperResult.stderr, /complete execution contract does not match/)

for (const mutatedWorkflow of [
  approvedSecurityWorkflow.replace('    permissions:\n      contents: read\n', '    env:\n      BASH_ENV: .github/no-op.sh\n    permissions:\n      contents: read\n'),
  approvedSecurityWorkflow.replace('env:\n  SAFE_VALUE: fixed\n', 'env:\n  SAFE_VALUE: fixed\n  BASH_ENV: .github/no-op.sh\n')
]) {
  const bashEnvRoot = fixture(approvedSecurityWorkflow, wiringPolicy)
  fs.writeFileSync(path.join(bashEnvRoot, '.github', 'workflows', 'ci.yml'), mutatedWorkflow)
  const result = runGuard(bashEnvRoot)
  assert.notEqual(result.status, 0)
  assert.match(result.stderr, /complete execution contract does not match/)
}

const workflowDefaultsRoot = fixture(approvedSecurityWorkflow, wiringPolicy)
fs.writeFileSync(
  path.join(workflowDefaultsRoot, '.github', 'workflows', 'ci.yml'),
  approvedSecurityWorkflow.replace('permissions:\n', 'defaults:\n  run:\n    shell: /usr/bin/true {0}\npermissions:\n')
)
const workflowDefaultsResult = runGuard(workflowDefaultsRoot)
assert.notEqual(workflowDefaultsResult.status, 0)
assert.match(workflowDefaultsResult.stderr, /complete execution contract does not match/)

const changedProtectedFileRoot = fixture(approvedSecurityWorkflow, wiringPolicy)
fs.appendFileSync(path.join(changedProtectedFileRoot, 'scripts', 'security', 'protected.sh'), 'changed\n')
const changedProtectedFileResult = runGuard(changedProtectedFileRoot)
assert.notEqual(changedProtectedFileResult.status, 0)
assert.match(changedProtectedFileResult.stderr, /does not match its protected Gitleaks SHA-256/)

const changedGitleaksConfigRoot = fixture(approvedSecurityWorkflow, wiringPolicy)
fs.appendFileSync(path.join(changedGitleaksConfigRoot, '.gitleaks.toml'), '# weakened after review\n')
const changedGitleaksConfigResult = runGuard(changedGitleaksConfigRoot)
assert.notEqual(changedGitleaksConfigResult.status, 0)
assert.match(changedGitleaksConfigResult.stderr, /\.gitleaks\.toml does not match its protected Gitleaks SHA-256/)

console.log('[ci-supply-chain-policy-test] OK')
