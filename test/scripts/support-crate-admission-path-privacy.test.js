#!/usr/bin/env node

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')

const repoRoot = path.resolve(__dirname, '../..')
const binary = fs.readFileSync(path.join(repoRoot, 'native/support-crate-admission/darwin-arm64/hxrs-support-crate-admission'))
for (const prefix of [repoRoot, os.homedir()]) {
  assert.equal(binary.includes(Buffer.from(prefix)), false, 'packaged helper must not contain a checkout or home path')
}
console.log('[support-crate-admission-path-privacy-test] OK')
