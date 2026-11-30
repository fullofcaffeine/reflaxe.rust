const assert = require('node:assert/strict')
const crypto = require('node:crypto')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')

const root = path.resolve(__dirname, '..', '..')
const installer = path.join(root, 'scripts', 'security', 'install-gitleaks.sh')
const installerSource = fs.readFileSync(installer, 'utf8')
const protectedBash = fs.existsSync('/usr/bin/bash') ? '/usr/bin/bash' : '/bin/bash'

assert.match(installerSource, /const archive = fs\.readFileSync\(archivePath\)/, 'archive verification must retain one byte buffer')
assert.match(installerSource, /input: archive/, 'tar extraction must consume the retained verified archive bytes')
assert(!installerSource.includes('tar -xzf "$archive"'), 'the installer must not reopen the archive pathname after verification')
const fixtureRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-gitleaks-'))
const payload = path.join(fixtureRoot, 'payload')
const archive = path.join(fixtureRoot, 'gitleaks_test_linux_x64.tar.gz')
const policy = path.join(fixtureRoot, 'policy.json')
const installDir = path.join(fixtureRoot, 'bin')
const executionMarker = path.join(fixtureRoot, 'executed')
const extractionMarker = path.join(fixtureRoot, 'extracted')
const rejectedInstallDir = path.join(fixtureRoot, 'rejected-bin')
fs.mkdirSync(payload)
fs.writeFileSync(
  path.join(payload, 'gitleaks'),
  '#!/usr/bin/env bash\n[[ -z "${GITLEAKS_EXECUTION_MARKER:-}" ]] || touch "$GITLEAKS_EXECUTION_MARKER"\necho 1.2.3\n',
  { mode: 0o755 }
)

const tarResult = spawnSync('tar', ['-czf', archive, '-C', payload, 'gitleaks'], { encoding: 'utf8' })
assert.equal(tarResult.status, 0, tarResult.stderr)
const digest = crypto.createHash('sha256').update(fs.readFileSync(archive)).digest('hex')
fs.writeFileSync(policy, `${JSON.stringify({
  downloads: {
    gitleaks: {
      version: '1.2.3',
      artifacts: { linux_x64: { file: path.basename(archive), sha256: digest } }
    }
  }
}, null, 2)}\n`)

const verified = spawnSync('bash', [installer, '--verify-only', '--archive', archive, '--policy', policy], {
  cwd: root,
  encoding: 'utf8'
})
assert.equal(verified.status, 0, verified.stderr)

const protectedEnv = {
  HOME: fixtureRoot,
  LANG: 'C',
  PATH: '/usr/bin:/bin',
  RUNNER_TEMP: fixtureRoot,
  GITLEAKS_APPROVED_VERSION: '1.2.3',
  GITLEAKS_APPROVED_ASSET: path.basename(archive),
  GITLEAKS_APPROVED_SHA256: digest,
  GITLEAKS_NODE_BIN: process.execPath
}
const protectedVerified = spawnSync(protectedBash, ['-s', '--', '--verify-only', '--archive', archive], {
  cwd: root,
  encoding: 'utf8',
  env: protectedEnv,
  input: installerSource
})
assert.equal(protectedVerified.status, 0, protectedVerified.stderr)

if (process.platform === 'linux' && process.arch === 'x64') {
  const accepted = spawnSync('bash', [installer, '--install-dir', installDir, '--archive', archive, '--policy', policy], {
    cwd: root,
    encoding: 'utf8'
  })
  assert.equal(accepted.status, 0, accepted.stderr)
  assert.equal(fs.existsSync(path.join(installDir, 'gitleaks')), true)

  const protectedInstallDir = path.join(fixtureRoot, 'protected-bin')
  const protectedAccepted = spawnSync(protectedBash, ['-s', '--', '--install-dir', protectedInstallDir, '--archive', archive], {
    cwd: root,
    encoding: 'utf8',
    env: protectedEnv,
    input: installerSource
  })
  assert.equal(protectedAccepted.status, 0, protectedAccepted.stderr)
  const protectedScan = spawnSync(path.join(protectedInstallDir, 'gitleaks'), ['version'], { encoding: 'utf8' })
  assert.equal(protectedScan.status, 0, protectedScan.stderr)
  assert.equal(protectedScan.stdout.trim(), '1.2.3')
}

fs.appendFileSync(archive, 'changed bytes')
const fakeBin = path.join(fixtureRoot, 'fake-bin')
fs.mkdirSync(fakeBin)
fs.writeFileSync(
  path.join(fakeBin, 'tar'),
  '#!/usr/bin/env bash\ntouch "$GITLEAKS_EXTRACTION_MARKER"\nexit 99\n',
  { mode: 0o755 }
)
const rejected = spawnSync('bash', [installer, '--install-dir', rejectedInstallDir, '--archive', archive, '--policy', policy], {
  cwd: root,
  encoding: 'utf8',
  env: {
    ...process.env,
    PATH: `${fakeBin}:${process.env.PATH}`,
    GITLEAKS_EXECUTION_MARKER: executionMarker,
    GITLEAKS_EXTRACTION_MARKER: extractionMarker
  }
})
assert.notEqual(rejected.status, 0)
assert.match(rejected.stderr, /checksum mismatch/)
assert.equal(fs.existsSync(extractionMarker), false, 'changed bytes must fail before extraction')
assert.equal(fs.existsSync(executionMarker), false, 'changed bytes must fail before binary execution')
assert.equal(fs.existsSync(path.join(rejectedInstallDir, 'gitleaks')), false, 'changed bytes must not install a binary')

if (process.platform === 'linux' && process.arch === 'x64') {
  const wrongPayload = path.join(fixtureRoot, 'wrong-payload')
  const wrongArchive = path.join(fixtureRoot, 'gitleaks_wrong_linux_x64.tar.gz')
  const wrongPolicy = path.join(fixtureRoot, 'wrong-policy.json')
  const wrongInstallDir = path.join(fixtureRoot, 'wrong-bin')
  fs.mkdirSync(wrongPayload)
  fs.writeFileSync(path.join(wrongPayload, 'gitleaks'), '#!/usr/bin/env bash\necho 9.9.9\n', { mode: 0o755 })
  const wrongTar = spawnSync('tar', ['-czf', wrongArchive, '-C', wrongPayload, 'gitleaks'], { encoding: 'utf8' })
  assert.equal(wrongTar.status, 0, wrongTar.stderr)
  const wrongDigest = crypto.createHash('sha256').update(fs.readFileSync(wrongArchive)).digest('hex')
  fs.writeFileSync(wrongPolicy, `${JSON.stringify({
    downloads: {
      gitleaks: {
        version: '1.2.3',
        artifacts: { linux_x64: { file: path.basename(wrongArchive), sha256: wrongDigest } }
      }
    }
  }, null, 2)}\n`)
  const wrongVersion = spawnSync(
    'bash',
    [installer, '--install-dir', wrongInstallDir, '--archive', wrongArchive, '--policy', wrongPolicy],
    { cwd: root, encoding: 'utf8' }
  )
  assert.notEqual(wrongVersion.status, 0)
  assert.match(wrongVersion.stderr, /binary reported 9\.9\.9/)
  assert.equal(fs.existsSync(path.join(wrongInstallDir, 'gitleaks')), false)
}

console.log('[install-gitleaks-test] OK')
