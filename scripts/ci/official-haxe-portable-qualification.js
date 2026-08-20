#!/usr/bin/env node

/**
 * Why:
 * Local fixtures cannot prove that an independently maintained Haxe test still compiles through the
 * packaged portable target. A broad upstream runner would also overstate which tests actually pass.
 *
 * What:
 * Validates one pinned manifest and, in run mode, materializes exactly three reviewed files from the
 * official Haxe revision, installs the generated Haxelib package, and observes generated Rust through
 * rustfmt, Cargo check, Cargo build, and runtime output.
 *
 * How:
 * Git object reads use the exact commit, then SHA-256 checks bind every selected file. The checked-in
 * adapter owns the narrow upstream-runner difference. The final JSON report records only repository-
 * relative identities and is suitable for CI artifact retention.
 */

const crypto = require('node:crypto')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')

const root = path.resolve(__dirname, '..', '..')
const defaultManifest = path.join(root, 'docs', 'official-haxe-portable-qualification.json')

function fail(message) {
  console.error(`[official-haxe-portable] ERROR: ${message}`)
  process.exit(1)
}

function parseArgs(argv) {
  const options = { mode: 'check', manifest: defaultManifest }
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index]
    if (arg === '--check') options.mode = 'check'
    else if (arg === '--run') options.mode = 'run'
    else if (arg === '--self-test-failure') options.mode = 'self-test-failure'
    else if (arg === '--manifest') {
      index += 1
      if (!argv[index]) fail('--manifest requires a path')
      options.manifest = path.resolve(argv[index])
    } else fail(`unknown argument: ${arg}`)
  }
  return options
}

function nonEmpty(value, label) {
  if (typeof value !== 'string' || value.trim().length === 0) fail(`${label} must be a non-empty string`)
}

function validate(manifest) {
  if (manifest.schemaVersion !== 1 || manifest.contract !== 'haxe-rust-official-haxe-portable-qualification')
    fail('unsupported manifest schema or contract')
  nonEmpty(manifest.upstream && manifest.upstream.repository, 'upstream.repository')
  if (manifest.upstream.tag !== '4.3.7') fail('upstream tag must remain 4.3.7')
  if (!/^[0-9a-f]{40}$/.test(manifest.upstream.revision)) fail('upstream revision must be a 40-character lowercase revision')
  if (!Array.isArray(manifest.scope)) fail('scope must be an array')
  const categories = manifest.scope.map((entry) => entry.category).sort()
  if (JSON.stringify(categories) !== JSON.stringify(['common', 'issues', 'unitstd']))
    fail('scope must contain exactly common, unitstd, and issues')
  const expectedObservation = { common: 'compile', unitstd: 'runtime', issues: 'runtime' }
  for (const entry of manifest.scope) {
    nonEmpty(entry.path, `${entry.category}.path`)
    if (path.posix.isAbsolute(entry.path) || entry.path.split('/').includes('..') || !entry.path.startsWith('tests/unit/src/'))
      fail(`${entry.category}.path must stay inside tests/unit/src`)
    if (!/^[0-9a-f]{64}$/.test(entry.sha256) || /^0+$/.test(entry.sha256))
      fail(`${entry.category}.sha256 must be a reviewed digest`)
    if (!['compile', 'runtime'].includes(entry.observedLevel))
      fail(`${entry.category}.observedLevel must be compile or runtime`)
    if (entry.observedLevel !== expectedObservation[entry.category])
      fail(`${entry.category}.observedLevel must be ${expectedObservation[entry.category]}`)
    nonEmpty(entry.reason, `${entry.category}.reason`)
  }
  if (manifest.claimBoundary && manifest.claimBoundary.surface !== 'portable-compiler')
    fail('qualification claim must apply to portable-compiler only')
  if (!Array.isArray(manifest.claimBoundary && manifest.claimBoundary.doesNotProve) || manifest.claimBoundary.doesNotProve.length === 0)
    fail('claim boundary must list excluded conclusions')
  if (!Array.isArray(manifest.deviations) || manifest.deviations.length === 0)
    fail('qualification requires reviewed deviations')
  nonEmpty(manifest.runner && manifest.runner.sourceRoot, 'runner.sourceRoot')
  nonEmpty(manifest.runner.main, 'runner.main')
  nonEmpty(manifest.runner.expectedStdout, 'runner.expectedStdout')
  if (!fs.existsSync(path.join(root, manifest.runner.sourceRoot))) fail('runner.sourceRoot does not exist')
}

function command(executable, args, options = {}) {
  const result = spawnSync(executable, args, {
    cwd: options.cwd || root,
    env: options.env || process.env,
    encoding: 'utf8',
    maxBuffer: 16 * 1024 * 1024
  })
  if (result.status !== 0) {
    const output = `${result.stdout || ''}${result.stderr || ''}`.trim()
    fail(`${path.basename(executable)} ${args.join(' ')} failed with status ${result.status}${output ? `:\n${output}` : ''}`)
  }
  return result.stdout || ''
}

function digest(bytes) {
  return crypto.createHash('sha256').update(bytes).digest('hex')
}

function verifySource(entry, bytes, prefix = '') {
  const actualDigest = digest(bytes)
  if (actualDigest !== entry.sha256) fail(`${prefix}${entry.path} differs from its reviewed digest`)
  return actualDigest
}

function runQualification(manifest) {
  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-official-qualification-'))
  const output = path.resolve(process.env.OFFICIAL_HAXE_QUALIFICATION_OUT || path.join(root, '.cache', 'official-haxe-portable-qualification'))
  const checkout = process.env.OFFICIAL_HAXE_CHECKOUT
    ? path.resolve(process.env.OFFICIAL_HAXE_CHECKOUT)
    : path.join(work, 'haxe')
  const app = path.join(work, 'app')
  const upstreamSource = path.join(app, 'upstream')
  const packageZip = path.join(work, 'reflaxe.rust.zip')
  try {
    if (!process.env.OFFICIAL_HAXE_CHECKOUT) {
      fs.mkdirSync(checkout, { recursive: true })
      command('git', ['init', '-q'], { cwd: checkout })
      command('git', ['remote', 'add', 'origin', manifest.upstream.repository], { cwd: checkout })
      command('git', ['fetch', '--depth', '1', 'origin', manifest.upstream.revision], { cwd: checkout })
      command('git', ['checkout', '--detach', 'FETCH_HEAD'], { cwd: checkout })
    }
    const actualRevision = command('git', ['rev-parse', 'HEAD'], { cwd: checkout }).trim()
    if (actualRevision !== manifest.upstream.revision)
      fail(`checkout revision ${actualRevision} does not match pinned revision ${manifest.upstream.revision}`)

    fs.mkdirSync(upstreamSource, { recursive: true })
    const sources = []
    for (const entry of manifest.scope) {
      const bytes = Buffer.from(command('git', ['show', `${manifest.upstream.revision}:${entry.path}`], { cwd: checkout }), 'utf8')
      const actualDigest = verifySource(entry, bytes)
      const relative = entry.path.slice('tests/unit/src/'.length)
      const destination = path.join(upstreamSource, relative)
      fs.mkdirSync(path.dirname(destination), { recursive: true })
      fs.writeFileSync(destination, bytes)
      sources.push({ category: entry.category, path: entry.path, sha256: actualDigest, observedLevel: entry.observedLevel })
    }

    fs.cpSync(path.join(root, manifest.runner.sourceRoot), path.join(app, 'src'), { recursive: true })
    if (process.env.OFFICIAL_HAXE_PACKAGE_ZIP) {
      const reviewedPackage = path.resolve(process.env.OFFICIAL_HAXE_PACKAGE_ZIP)
      if (!fs.existsSync(reviewedPackage)) fail(`reviewed package does not exist: ${reviewedPackage}`)
      fs.copyFileSync(reviewedPackage, packageZip)
    } else {
      command('bash', ['scripts/release/package-haxelib.sh', packageZip])
    }
    command(path.join(root, 'node_modules', '.bin', 'haxelib'), ['newrepo'], { cwd: app })
    command(path.join(root, 'node_modules', '.bin', 'haxelib'), ['install', packageZip, '--always'], { cwd: app })
    const haxerc = JSON.parse(fs.readFileSync(path.join(root, '.haxerc'), 'utf8'))
    fs.writeFileSync(path.join(app, '.haxerc'), `${JSON.stringify({ version: haxerc.version, resolveLibs: 'haxelib' }, null, 2)}\n`)
    const unitstd = path.join(upstreamSource, manifest.scope.find((entry) => entry.category === 'unitstd').path.slice('tests/unit/src/'.length))
    command(path.join(root, 'node_modules', '.bin', 'haxe'), [
      '-cp', 'src', '-cp', 'upstream', '-lib', 'reflaxe.rust', '-main', manifest.runner.main,
      '-D', 'rust_output=out', '-D', 'rust_no_build', '-D', `official_haxe_unitstd=${unitstd}`
    ], { cwd: app })
    command('cargo', ['fmt', '--all'], { cwd: path.join(app, 'out') })
    command('cargo', ['fmt', '--all', '--check'], { cwd: path.join(app, 'out') })
    command('cargo', ['generate-lockfile'], { cwd: path.join(app, 'out') })
    command('cargo', ['check', '--locked'], { cwd: path.join(app, 'out') })
    command('cargo', ['build', '--locked'], { cwd: path.join(app, 'out') })
    const stdout = command('cargo', ['run', '--quiet', '--locked'], { cwd: path.join(app, 'out') })
    if (stdout !== manifest.runner.expectedStdout)
      fail(`runtime stdout differed: ${JSON.stringify(stdout)}`)

    const failureOutput = path.join(app, 'out-failure')
    command(path.join(root, 'node_modules', '.bin', 'haxe'), [
      '-cp', 'src', '-cp', 'upstream', '-lib', 'reflaxe.rust', '-main', manifest.runner.main,
      '-D', 'rust_output=out-failure', '-D', 'rust_no_build', '-D', `official_haxe_unitstd=${unitstd}`,
      '-D', 'official_haxe_inject_failure'
    ], { cwd: app })
    command('cargo', ['generate-lockfile'], { cwd: failureOutput })
    const injected = spawnSync('cargo', ['run', '--quiet', '--locked'], {
      cwd: failureOutput,
      env: process.env,
      encoding: 'utf8',
      maxBuffer: 16 * 1024 * 1024
    })
    if (injected.status !== 106) {
      const injectedOutput = `${injected.stdout || ''}${injected.stderr || ''}`.trim()
      fail(`runtime failure injection exited with ${injected.status}; expected 106${injectedOutput ? `:\n${injectedOutput}` : ''}`)
    }

    fs.rmSync(output, { recursive: true, force: true })
    fs.mkdirSync(output, { recursive: true })
    fs.cpSync(path.join(app, 'out'), path.join(output, 'generated-crate'), {
      recursive: true,
      filter: (source) => path.basename(source) !== 'target'
    })
    const report = {
      schemaVersion: 1,
      contract: 'haxe-rust-official-haxe-portable-qualification-result',
      upstream: manifest.upstream,
      sources,
      stages: ['packaged-haxelib-install', 'haxe-portable-compile', 'cargo-fmt', 'cargo-lock', 'cargo-check', 'cargo-build', 'runtime', 'runtime-failure-injection'],
      failureInjection: { stage: 'runtime', expectedExitCode: 106, observedExitCode: injected.status },
      stdout,
      claimBoundary: manifest.claimBoundary,
      deviations: manifest.deviations
    }
    fs.writeFileSync(path.join(output, 'report.json'), `${JSON.stringify(report, null, 2)}\n`)
    console.log(`[official-haxe-portable] PASS: ${sources.length} pinned scopes through packaged portable output`)
  } finally {
    fs.rmSync(work, { recursive: true, force: true })
  }
}

const options = parseArgs(process.argv.slice(2))
let manifest
try {
  manifest = JSON.parse(fs.readFileSync(options.manifest, 'utf8'))
} catch (error) {
  fail(`cannot read manifest: ${error.message}`)
}
validate(manifest)
if (options.mode === 'self-test-failure')
  verifySource(manifest.scope[0], Buffer.from('deliberately incorrect upstream source\n'), 'deliberate harness failure: ')
else if (options.mode === 'run') runQualification(manifest)
else console.log('[official-haxe-portable] manifest contract OK')
