#!/usr/bin/env node
'use strict'

const fs = require('node:fs')
const path = require('node:path')
const crypto = require('node:crypto')
const { spawnSync } = require('node:child_process')
const os = require('node:os')
const YAML = require('yaml')

function fail(message) {
  console.error(`[guard:ci-supply-chain] ERROR: ${message}`)
  process.exitCode = 1
}

function parseArgs(argv) {
  let root = process.cwd()
  let printGitleaksExecutionSha256 = false
  let runGitleaks = false
  for (let index = 0; index < argv.length; index += 1) {
    if (argv[index] === '--root' && argv[index + 1]) {
      root = path.resolve(argv[index + 1])
      index += 1
      continue
    }
    if (argv[index] === '--print-gitleaks-execution-sha256') {
      printGitleaksExecutionSha256 = true
      continue
    }
    if (argv[index] === '--run-gitleaks') {
      runGitleaks = true
      continue
    }
    throw new Error(`unknown argument: ${argv[index]}`)
  }
  return { root, printGitleaksExecutionSha256, runGitleaks }
}

function workflowFiles(directory) {
  if (!fs.existsSync(directory)) return []
  return fs.readdirSync(directory)
    .filter((name) => name.endsWith('.yml') || name.endsWith('.yaml'))
    .sort()
    .map((name) => path.join(directory, name))
}

function isRecord(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
}

function stableObject(value) {
  if (Array.isArray(value)) return value.map(stableObject)
  if (!isRecord(value)) return value
  return Object.fromEntries(Object.keys(value).sort().map((key) => [key, stableObject(value[key])]))
}

function sha256(value) {
  return crypto.createHash('sha256').update(JSON.stringify(stableObject(value))).digest('hex')
}

function sameValue(left, right) {
  return JSON.stringify(stableObject(left)) === JSON.stringify(stableObject(right))
}

function validatePolicy(policy, policyPath) {
  if (policy.schemaVersion !== 1) fail(`${policyPath} must use schemaVersion 1`)
  for (const field of ['actions', 'downloads', 'workflowPermissions', 'writeJobs']) {
    if (!isRecord(policy[field])) fail(`${policyPath} must define ${field}`)
  }
  if (!isRecord(policy.gitleaksWiring)
    || typeof policy.gitleaksWiring.workflow !== 'string'
    || typeof policy.gitleaksWiring.job !== 'string'
    || !isRecord(policy.gitleaksWiring.step)
    || !/^[0-9a-f]{64}$/.test(policy.gitleaksWiring.executionSha256 || '')) {
    fail(`${policyPath} must define an exact gitleaksWiring workflow, job, step, and execution SHA-256`)
  }
  if (!isRecord(policy.gitleaksWiring.protectedFiles) || Object.keys(policy.gitleaksWiring.protectedFiles).length === 0) {
    fail(`${policyPath} must define protected Gitleaks file hashes`)
  }

  for (const [action, approval] of Object.entries(policy.actions || {})) {
    if (!/^[^/\s]+\/[^\s]+$/.test(action)) fail(`invalid action name in policy: ${action}`)
    if (!isRecord(approval) || typeof approval.version !== 'string' || approval.version.length === 0) {
      fail(`${action} must have a readable version label`)
    }
    if (!isRecord(approval) || !/^[0-9a-f]{40}$/.test(approval.commit || '')) {
      fail(`${action} must have a full lowercase 40-character commit SHA`)
    }
  }

  for (const [tool, download] of Object.entries(policy.downloads || {})) {
    if (!isRecord(download) || typeof download.version !== 'string' || download.version.length === 0) {
      fail(`${tool} must have a version`)
      continue
    }
    for (const [platform, artifact] of Object.entries(download.artifacts || {})) {
      if (!isRecord(artifact) || typeof artifact.file !== 'string' || artifact.file.length === 0) {
        fail(`${tool}.${platform} must have an artifact file name`)
      }
      if (!isRecord(artifact) || !/^[0-9a-f]{64}$/.test(artifact.sha256 || '')) {
        fail(`${tool}.${platform} must have a lowercase SHA-256 value`)
      }
    }
  }
}

function validateProtectedFiles(root, wiring) {
  const buffers = {}
  for (const [relative, expected] of Object.entries(wiring.protectedFiles)) {
    if (!/^[0-9a-f]{64}$/.test(expected)) {
      fail(`${relative} must have a lowercase protected SHA-256 value`)
      continue
    }
    const file = path.join(root, relative)
    if (!fs.existsSync(file)) {
      fail(`${relative} does not match its protected Gitleaks SHA-256`)
      continue
    }
    const buffer = fs.readFileSync(file)
    if (sha256Buffer(buffer) !== expected) fail(`${relative} does not match its protected Gitleaks SHA-256`)
    buffers[relative] = buffer
  }
  return buffers
}

function sha256File(file) {
  return sha256Buffer(fs.readFileSync(file))
}

function sha256Buffer(buffer) {
  return crypto.createHash('sha256').update(buffer).digest('hex')
}

function runGitleaksDetectorCanary(executable, configPath, temporaryRoot, baseEnv) {
  const canaryRoot = fs.mkdtempSync(path.join(temporaryRoot, 'haxe-rust-gitleaks-canary.'))
  try {
    const githubToken = ['ghp_', 'A1b2C3d4E5f6G7h8I9j0K1l2M3n4O5p6Q7r8'].join('')
    fs.writeFileSync(path.join(canaryRoot, 'known-secret.txt'), `token=${githubToken}\n`, { mode: 0o600 })
    const result = spawnSync(executable, [
      'detect', '--no-git', '--source', canaryRoot, '--config', configPath,
      '--redact', '--no-banner', '--exit-code', '73'
    ], {
      cwd: canaryRoot,
      env: baseEnv,
      stdio: 'ignore'
    })
    if (result.error) throw result.error
    if (result.status !== 73) {
      fail(`pinned Gitleaks detector canary returned ${result.status == null ? 'no status' : result.status}; expected secret-detection exit 73`)
      return false
    }
    return true
  } finally {
    fs.rmSync(canaryRoot, { recursive: true, force: true })
  }
}

function parseWorkflow(content, relative) {
  const document = YAML.parseDocument(content, {
    merge: false,
    uniqueKeys: true,
    maxAliasCount: 100
  })
  if (document.errors.length > 0) {
    for (const error of document.errors) fail(`${relative}: invalid or ambiguous YAML: ${error.message}`)
    return null
  }
  const workflow = document.toJS({ maxAliasCount: 100 })
  if (!isRecord(workflow)) {
    fail(`${relative}: workflow root must be a mapping`)
    return null
  }

  function rejectMergeKeys(value, location) {
    if (Array.isArray(value)) {
      value.forEach((entry, index) => rejectMergeKeys(entry, `${location}[${index}]`))
      return
    }
    if (!isRecord(value)) return
    if (Object.prototype.hasOwnProperty.call(value, '<<')) {
      fail(`${relative}:${location} YAML merge keys are not allowed in security-reviewed workflows`)
    }
    for (const [key, child] of Object.entries(value)) rejectMergeKeys(child, `${location}.${key}`)
  }
  rejectMergeKeys(workflow, '$')
  return workflow
}

function triggerNames(onValue) {
  if (typeof onValue === 'string') return [onValue]
  if (Array.isArray(onValue)) return onValue.filter((value) => typeof value === 'string')
  if (isRecord(onValue)) return Object.keys(onValue)
  return []
}

function validateActionReference(reference, location, policy) {
  if (typeof reference !== 'string') {
    fail(`${location} action reference must be a string`)
    return
  }
  if (reference.startsWith('./')) {
    fail(`${location} mutable workspace action ${reference} is not allowed`)
    return
  }
  if (reference.startsWith('docker://')) {
    fail(`${location} container actions require a reviewed digest policy before use`)
    return
  }

  const separator = reference.lastIndexOf('@')
  if (separator <= 0) {
    fail(`${location} action reference must contain @`)
    return
  }
  const action = reference.slice(0, separator)
  const commit = reference.slice(separator + 1)
  if (!/^[0-9a-f]{40}$/.test(commit)) {
    fail(`${location} ${action} must use a full 40-character commit SHA`)
    return
  }
  const approval = policy.actions[action]
  if (!approval) {
    fail(`${location} ${action} is not present in the approved action policy`)
    return
  }
  if (approval.commit !== commit) {
    fail(`${location} ${action}@${commit} does not match the approved commit ${approval.commit}`)
  }
}

function validatePermissions(relative, workflow, policy) {
  const approval = policy.workflowPermissions[relative]
  if (!isRecord(approval)) {
    fail(`${relative}: workflow has no permissions policy`)
    return
  }
  if (!sameValue(workflow.permissions, approval.topLevel)) {
    fail(`${relative}: top-level permissions do not match the approved policy`)
  }

  const jobs = isRecord(workflow.jobs) ? workflow.jobs : {}
  const approvedJobs = isRecord(approval.jobs) ? approval.jobs : {}
  for (const [jobId, job] of Object.entries(jobs)) {
    if (!isRecord(job)) continue
    const actual = job.permissions
    const approved = approvedJobs[jobId]
    if (actual === undefined && approved === undefined) continue
    if (!sameValue(actual, approved)) {
      fail(`${relative}:jobs.${jobId}.permissions do not match the approved policy`)
    }
  }
  for (const jobId of Object.keys(approvedJobs)) {
    if (!isRecord(jobs[jobId]) || jobs[jobId].permissions === undefined) {
      fail(`${relative}: approved job permissions are missing from jobs.${jobId}`)
    }
  }
}

function validateWriteJobs(relative, workflow, policy, triggers) {
  const jobs = isRecord(workflow.jobs) ? workflow.jobs : {}
  const observedWriteJobs = new Set()
  for (const [jobId, job] of Object.entries(jobs)) {
    if (!isRecord(job) || !isRecord(job.permissions)) continue
    const hasWrite = Object.values(job.permissions).some((value) => value === 'write')
    if (!hasWrite) continue
    const key = `${relative}#${jobId}`
    observedWriteJobs.add(key)
    const approval = policy.writeJobs[key]
    if (!isRecord(approval)) {
      fail(`${relative}:jobs.${jobId} has write permission without an approved write-job contract`)
      continue
    }
    if (approval.exclusiveTrigger === true && !sameValue(triggers.sort(), [approval.trigger])) {
      fail(`${key} must use only the ${approval.trigger} trigger`)
    }
    if (approval.exclusiveTrigger !== true && !triggers.includes(approval.trigger)) {
      fail(`${key} requires the ${approval.trigger} trigger`)
    }
    if (!sameValue(workflow.on[approval.trigger], approval.triggerConfig)) {
      fail(`${key} trigger configuration does not match the approved write-job contract`)
    }
    if ((job.if ?? null) !== approval.condition) {
      fail(`${key} condition does not match the approved write-job contract`)
    }
    const actualNeeds = typeof job.needs === 'string' ? [job.needs] : (Array.isArray(job.needs) ? job.needs : [])
    if (!sameValue(actualNeeds, approval.needs)) {
      fail(`${key} dependencies do not match the approved write-job contract`)
    }
  }
  for (const key of Object.keys(policy.writeJobs).filter((entry) => entry.startsWith(`${relative}#`))) {
    if (!observedWriteJobs.has(key)) fail(`${key} is approved for write permission but the matching write job is absent`)
  }
}

function validateGitleaksWiring(relative, workflow, policy) {
  const wiring = policy.gitleaksWiring
  if (relative !== wiring.workflow) return
  const job = workflow.jobs && workflow.jobs[wiring.job]
  if (!isRecord(job) || !Array.isArray(job.steps)) {
    fail(`${relative}:jobs.${wiring.job} must contain executable steps`)
    return
  }
  if (gitleaksExecutionSha256(workflow, wiring.job) !== wiring.executionSha256) {
    fail(`${relative}:jobs.${wiring.job} complete execution contract does not match the approved SHA-256`)
  }
  if (job['continue-on-error'] !== undefined) {
    fail(`${relative}:jobs.${wiring.job} must not set continue-on-error`)
  }
  if (job.defaults !== undefined) {
    fail(`${relative}:jobs.${wiring.job} must not set defaults that can alter the protected Gitleaks step`)
  }
  let commandCalls = 0
  for (const [index, step] of job.steps.entries()) {
    if (!isRecord(step) || typeof step.run !== 'string') continue
    if (step.run.trim() === wiring.step.run.trim()) {
      commandCalls += 1
      if (!sameValue(step, wiring.step)) {
        fail(`${relative}:jobs.${wiring.job}.steps[${index}] does not match the exact protected Gitleaks step`)
      }
    }
    const activeLines = step.run.split(/\r?\n/).map((line) => line.trim()).filter((line) => line && !line.startsWith('#'))
    if (activeLines.some((line) => /gitleaks\/gitleaks\/releases\/download|tar\b.*gitleaks|gitleaks.*\btar\b/.test(line))) {
      fail(`${relative}:jobs.${wiring.job}.steps[${index}] bypasses the approved Gitleaks installer`)
    }
  }
  if (commandCalls !== 1) {
    fail(`${relative}:jobs.${wiring.job} must contain exactly one exact Gitleaks install-and-scan step`)
  }
}

function gitleaksExecutionSha256(workflow, jobId) {
  const job = workflow.jobs && workflow.jobs[jobId]
  if (!isRecord(job)) throw new Error(`cannot calculate Gitleaks execution SHA-256: jobs.${jobId} is absent`)
  const { permissions: separatelyOwnedPermissions, ...jobExecution } = job
  return sha256({
    workflowDefaults: workflow.defaults ?? null,
    workflowEnv: workflow.env ?? null,
    job: jobExecution
  })
}

function validateWorkflow(file, root, policy) {
  const relative = path.relative(root, file).split(path.sep).join('/')
  const workflow = parseWorkflow(fs.readFileSync(file, 'utf8'), relative)
  if (!workflow) return
  const triggers = triggerNames(workflow.on)
  if (triggers.length === 0) fail(`${relative}: workflow must declare at least one trigger`)
  if (triggers.includes('pull_request_target')) {
    fail(`${relative}: pull_request_target is not allowed because it can combine trusted credentials with untrusted pull-request input`)
  }

  validatePermissions(relative, workflow, policy)
  validateWriteJobs(relative, workflow, policy, triggers)
  validateGitleaksWiring(relative, workflow, policy)

  const jobs = isRecord(workflow.jobs) ? workflow.jobs : {}
  for (const [jobId, job] of Object.entries(jobs)) {
    if (!isRecord(job)) continue
    if (job.uses !== undefined) validateActionReference(job.uses, `${relative}:jobs.${jobId}.uses`, policy)
    if (!Array.isArray(job.steps)) continue
    job.steps.forEach((step, index) => {
      if (isRecord(step) && step.uses !== undefined) {
        validateActionReference(step.uses, `${relative}:jobs.${jobId}.steps[${index}].uses`, policy)
      }
    })
  }
}

function main() {
  const { root, printGitleaksExecutionSha256, runGitleaks } = parseArgs(process.argv.slice(2))
  const policyPath = path.join(root, '.github', 'ci-supply-chain-policy.json')
  const workflowDirectory = path.join(root, '.github', 'workflows')
  const policySource = fs.readFileSync(policyPath, 'utf8')
  const policyDocument = YAML.parseDocument(policySource, { merge: false, uniqueKeys: true, maxAliasCount: 0 })
  if (policyDocument.errors.length > 0) {
    throw new Error(`${path.relative(root, policyPath)} has duplicate or invalid keys: ${policyDocument.errors.map((error) => error.message).join('; ')}`)
  }
  const policy = JSON.parse(policySource)
  validatePolicy(policy, path.relative(root, policyPath))
  const protectedBuffers = validateProtectedFiles(root, policy.gitleaksWiring)

  if (printGitleaksExecutionSha256) {
    const wiring = policy.gitleaksWiring
    const file = path.join(root, wiring.workflow)
    const workflow = parseWorkflow(fs.readFileSync(file, 'utf8'), wiring.workflow)
    if (workflow && !process.exitCode) console.log(gitleaksExecutionSha256(workflow, wiring.job))
    return
  }

  const files = workflowFiles(workflowDirectory)
  for (const file of files) validateWorkflow(file, root, policy)
  const actualPaths = files.map((file) => path.relative(root, file).split(path.sep).join('/')).sort()
  const policyPaths = Object.keys(policy.workflowPermissions || {}).sort()
  if (!sameValue(actualPaths, policyPaths)) {
    fail('workflow permission policy must list every .yml and .yaml workflow exactly once')
  }
  if (!actualPaths.includes(policy.gitleaksWiring.workflow)) {
    fail('gitleaksWiring.workflow must name an existing workflow')
  }

  if (!process.exitCode) console.log('[guard:ci-supply-chain] OK')
  if (!process.exitCode && runGitleaks) {
    const tool = policy.downloads.gitleaks
    const artifact = tool.artifacts.linux_x64
    const temporaryRoot = process.env.RUNNER_TEMP || os.tmpdir()
    const installDir = fs.mkdtempSync(path.join(temporaryRoot, 'haxe-rust-gitleaks-bin.'))
    try {
      const baseEnv = { HOME: temporaryRoot, LANG: 'C', PATH: '/usr/bin:/bin', RUNNER_TEMP: temporaryRoot }
      const configPath = path.join(installDir, '.gitleaks.toml')
      fs.writeFileSync(configPath, protectedBuffers['.gitleaks.toml'], { flag: 'wx', mode: 0o600 })
      const install = spawnSync('/usr/bin/bash', ['-s', '--', '--install-dir', installDir], {
        cwd: root,
        env: {
          ...baseEnv,
          GITLEAKS_APPROVED_VERSION: tool.version,
          GITLEAKS_APPROVED_ASSET: artifact.file,
          GITLEAKS_APPROVED_SHA256: artifact.sha256,
          GITLEAKS_NODE_BIN: process.execPath
        },
        input: protectedBuffers['scripts/security/install-gitleaks.sh'],
        stdio: ['pipe', 'inherit', 'inherit']
      })
      if (install.error) throw install.error
      if (install.status !== 0) process.exitCode = install.status || 1
      if (!process.exitCode) {
        runGitleaksDetectorCanary(path.join(installDir, 'gitleaks'), configPath, temporaryRoot, baseEnv)
      }
      if (!process.exitCode) {
        const scan = spawnSync('/usr/bin/bash', ['-s'], {
          cwd: root,
          env: { ...baseEnv, PATH: `${installDir}:/usr/bin:/bin`, GITLEAKS_CONFIG_PATH: configPath },
          input: protectedBuffers['scripts/security/run-gitleaks.sh'],
          stdio: ['pipe', 'inherit', 'inherit']
        })
        if (scan.error) throw scan.error
        if (scan.status !== 0) process.exitCode = scan.status || 1
      }
    } finally {
      fs.rmSync(installDir, { recursive: true, force: true })
    }
  }
}

try {
  main()
} catch (error) {
  fail(error instanceof Error ? error.message : String(error))
}
