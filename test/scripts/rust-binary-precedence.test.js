#!/usr/bin/env node
const assert = require('assert')
const cp = require('child_process')
const fs = require('fs')
const os = require('os')
const path = require('path')

const root = path.resolve(__dirname, '../..')
function run(command, args, cwd = root) {
  const result = cp.spawnSync(command, args, { cwd, encoding: 'utf8' })
  assert.strictEqual(result.status, 0, `${result.error || ''}\n${result.stdout}\n${result.stderr}`)
  return result.stdout
}
const args = ['node_modules/lix/bin/haxeshim.js', '-cp', 'src', '-cp', 'test/compiler',
  '-main', 'RustBinaryPrecedenceContract', '--interp']
const source = run(process.execPath, args)
assert.strictEqual(run(process.execPath, args), source, 'printer output must be repeatable')
const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'hxrs-binary-precedence-'))
try {
  fs.mkdirSync(path.join(temp, 'src'))
  fs.writeFileSync(path.join(temp, 'src/main.rs'), source)
  fs.writeFileSync(path.join(temp, 'Cargo.toml'),
    '[package]\nname = "binary-precedence-contract"\nversion = "0.0.0"\nedition = "2021"\n')
  run('cargo', ['clippy', '--offline', '--', '-D', 'warnings'], temp)
  run('cargo', ['run', '--offline', '--quiet'], temp)
} finally {
  fs.rmSync(temp, { recursive: true, force: true })
}
console.log('[rust-binary-precedence-test] OK')
