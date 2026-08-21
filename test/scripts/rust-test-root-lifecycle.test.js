#!/usr/bin/env node

const assert = require('node:assert/strict')
const fs = require('node:fs')
const net = require('node:net')
const os = require('node:os')
const path = require('node:path')
const { spawn, spawnSync } = require('node:child_process')

const repoRoot = path.resolve(__dirname, '..', '..')
const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'rust_test_root_warm_lifecycle')
const defaultHaxe = path.join(repoRoot, 'node_modules', '.bin', process.platform === 'win32' ? 'haxe.cmd' : 'haxe')
const haxe = process.env.HAXE_BIN || defaultHaxe
const haxeServer = process.env.HAXE_SERVER_BIN || haxe

function transcript(result) {
  return `${result.stdout || ''}${result.stderr || ''}`
}

async function unusedLoopbackPort() {
  const server = net.createServer()
  await new Promise((resolve, reject) => {
    server.once('error', reject)
    server.listen(0, '127.0.0.1', resolve)
  })
  const address = server.address()
  assert.notEqual(address, null)
  const port = address.port
  await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()))
  return port
}

async function waitForCompilerServer(port, compilerProcess) {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    const probe = spawnSync(haxe, ['--connect', String(port), '-version'], {
      cwd: repoRoot,
      encoding: 'utf8',
      env: process.env
    })
    if (probe.status === 0) return
    if (compilerProcess.exitCode !== null) {
      throw new Error(`Haxe compiler server exited early with status ${compilerProcess.exitCode}`)
    }
    await new Promise(resolve => setTimeout(resolve, 25))
  }
  throw new Error('Haxe compiler server did not become ready')
}

function compileThroughServer(port, fixture, output) {
  return spawnSync(haxe, [
    '--connect', String(port),
    'compile.hxml',
    '-D', `rust_output=${output}`
  ], {
    cwd: path.join(fixtureRoot, fixture),
    encoding: 'utf8',
    env: process.env
  })
}

function generatedSources(output) {
  const sourceRoot = path.join(output, 'src')
  const entries = fs.readdirSync(sourceRoot).sort()
  return entries.map(entry => [entry, fs.readFileSync(path.join(sourceRoot, entry), 'utf8')])
}

async function main() {
  const port = await unusedLoopbackPort()
  const temporaryRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-test-root-lifecycle-'))
  const withTestOutput = path.join(temporaryRoot, 'with-test')
  const withoutTestOutput = path.join(temporaryRoot, 'without-test')
  const implicitRootOutput = path.join(temporaryRoot, 'implicit-root')
  const ordinaryBuildOutput = path.join(temporaryRoot, 'ordinary-build')
  const compilerServer = spawn(haxeServer, ['--wait', String(port)], {
    cwd: repoRoot,
    stdio: 'ignore',
    env: process.env
  })

  try {
    await waitForCompilerServer(port, compilerServer)

    const firstResult = compileThroughServer(port, 'with_test', withTestOutput)
    assert.ifError(firstResult.error)
    assert.equal(firstResult.status, 0, transcript(firstResult))
    const firstSources = generatedSources(withTestOutput)
    const firstMain = fs.readFileSync(path.join(withTestOutput, 'src', 'main.rs'), 'utf8')
    const firstTestModule = fs.readFileSync(path.join(withTestOutput, 'src', 'unlinked_rust_tests.rs'), 'utf8')
    assert.match(firstMain, /fn unlinked_rust_tests_retained_without_link/,
      'the unreferenced rustTest method did not become a generated Rust test root')
    assert.match(firstMain, /fn conditional_rust_tests_retained_from_active_elseif/,
      'the active value-comparison #elseif branch did not become a generated Rust test root')
    assert.match(firstMain, /fn inline_conditional_rust_tests_retained_inline/,
      'an active inline conditional did not become a generated Rust test root')
    assert.match(firstMain, /fn inline_conditional_rust_tests_retained_dotted_define/,
      'an active dotted define did not become a generated Rust test root')
    assert.match(firstMain, /fn inline_conditional_rust_tests_retained_numeric_literal/,
      'an active numeric condition did not become a generated Rust test root')
    assert.match(firstTestModule, /match value/,
      'the warm fixture did not exercise final switch lowering')
    assert.doesNotMatch(firstTestModule, /return match/,
      'a final switch remained an explicit Rust return')

    const withoutResult = compileThroughServer(port, 'without_test', withoutTestOutput)
    assert.ifError(withoutResult.error)
    assert.equal(withoutResult.status, 0, transcript(withoutResult))
    const withoutMain = fs.readFileSync(path.join(withoutTestOutput, 'src', 'main.rs'), 'utf8')
    assert.doesNotMatch(withoutMain, /unlinked_rust_tests_retained_without_link/,
      'rustTest discovery leaked into the next warm compilation')
    assert.equal(fs.existsSync(path.join(withoutTestOutput, 'src', 'unlinked_rust_tests.rs')), false,
      'comment or string text made a dormant module a compilation root')

    const implicitRootResult = compileThroughServer(port, 'implicit_root', implicitRootOutput)
    assert.ifError(implicitRootResult.error)
    assert.equal(implicitRootResult.status, 0, transcript(implicitRootResult))
    const implicitRootMain = fs.readFileSync(path.join(implicitRootOutput, 'src', 'main.rs'), 'utf8')
    assert.match(implicitRootMain, /fn unlinked_rust_tests_retained_from_implicit_root/,
      'an implicit current-directory classpath did not become the main source root')

    const ordinaryBuildResult = compileThroughServer(port, 'ordinary_build', ordinaryBuildOutput)
    assert.ifError(ordinaryBuildResult.error)
    assert.equal(ordinaryBuildResult.status, 0, transcript(ordinaryBuildResult))
    const ordinaryBuildMain = fs.readFileSync(path.join(ordinaryBuildOutput, 'src', 'main.rs'), 'utf8')
    assert.doesNotMatch(ordinaryBuildMain, /unlinked_rust_tests|test_build_only|__hx_tests/,
      'an ordinary build retained an unreferenced Haxe-authored Rust test')
    assert.equal(fs.existsSync(path.join(ordinaryBuildOutput, 'src', 'unlinked_rust_tests.rs')), false,
      'an ordinary build emitted the unreferenced test module')

    fs.rmSync(withTestOutput, { recursive: true, force: true })
    const repeatedResult = compileThroughServer(port, 'with_test', withTestOutput)
    assert.ifError(repeatedResult.error)
    assert.equal(repeatedResult.status, 0, transcript(repeatedResult))
    assert.deepEqual(generatedSources(withTestOutput), firstSources,
      'repeating the rustTest-root build through one warm server changed generated Rust')
  } finally {
    fs.rmSync(temporaryRoot, { recursive: true, force: true })
    compilerServer.kill('SIGTERM')
    await new Promise(resolve => {
      if (compilerServer.exitCode !== null) return resolve()
      compilerServer.once('exit', resolve)
      setTimeout(() => {
        compilerServer.kill('SIGKILL')
        resolve()
      }, 2000).unref()
    })
  }

  process.stdout.write('[rust-test-root-lifecycle-test] OK\n')
}

main().catch(error => {
  process.stderr.write(`${error.stack || error}\n`)
  process.exitCode = 1
})
