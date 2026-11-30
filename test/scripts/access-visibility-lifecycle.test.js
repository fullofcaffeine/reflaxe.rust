#!/usr/bin/env node

const assert = require('node:assert/strict')
const fs = require('node:fs')
const net = require('node:net')
const os = require('node:os')
const path = require('node:path')
const { spawn, spawnSync } = require('node:child_process')

const repoRoot = path.resolve(__dirname, '..', '..')
const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'access_visibility_warm_lifecycle')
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

function compileThroughServer(port, output, withAccess) {
  const args = [
    '--connect', String(port),
    'compile.hxml',
    '-D', `rust_output=${output}`
  ]
  if (withAccess) args.push('-D', 'access_probe')
  return spawnSync(haxe, args, {
    cwd: fixtureRoot,
    encoding: 'utf8',
    env: process.env
  })
}

async function main() {
  const port = await unusedLoopbackPort()
  const temporaryRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-access-lifecycle-'))
  const accessOutput = path.join(temporaryRoot, 'access')
  const safeOutput = path.join(temporaryRoot, 'safe')
  const compilerServer = spawn(haxeServer, ['--wait', String(port)], {
    cwd: repoRoot,
    stdio: 'ignore',
    env: process.env
  })

  try {
    await waitForCompilerServer(port, compilerServer)

    const accessResult = compileThroughServer(port, accessOutput, true)
    assert.ifError(accessResult.error)
    assert.equal(accessResult.status, 0, transcript(accessResult))
    const accessTarget = fs.readFileSync(path.join(accessOutput, 'src', 'accesswarm_target.rs'), 'utf8')
    const accessMain = fs.readFileSync(path.join(accessOutput, 'src', 'main.rs'), 'utf8')
    assert.match(accessTarget, /pub\(crate\) fn hidden\(/,
      'the exact private target member did not receive crate visibility')
    assert.doesNotMatch(accessTarget, /pub\(crate\) fn untouched\(/,
      'an unreferenced private target member received crate visibility')
    assert.match(accessTarget, /pub\(crate\) fn inherited_only\(/,
      'a private static helper used by an inherited child body needs crate visibility')
    assert.doesNotMatch(accessTarget, /pub\(crate\) fn overridden_only\(/,
      'an overridden base body must not widen its private static helper')
    assert.doesNotMatch(accessMain, /pub\(crate\) fn local_only\(/,
      'caller-side @:access metadata widened the caller itself')

    const safeResult = compileThroughServer(port, safeOutput, false)
    assert.ifError(safeResult.error)
    assert.equal(safeResult.status, 0, transcript(safeResult))
    const safeTarget = fs.readFileSync(path.join(safeOutput, 'src', 'accesswarm_target.rs'), 'utf8')
    assert.doesNotMatch(safeTarget, /pub\(crate\) fn hidden\(/,
      'private access state leaked into the next warm compilation')
    assert.doesNotMatch(safeTarget, /pub\(crate\) fn inherited_only\(/,
      'a non-emitted extern child widened an inherited private helper in the next warm request')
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

  process.stdout.write('[access-visibility-lifecycle-test] OK\n')
}

main().catch(error => {
  process.stderr.write(`${error.stack || error}\n`)
  process.exitCode = 1
})
