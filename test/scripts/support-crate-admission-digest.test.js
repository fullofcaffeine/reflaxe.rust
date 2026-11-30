#!/usr/bin/env node

const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { withHelperDigest } = require('../../tools/support-crate-admission-helper/locator-digest')

const locator = fs.readFileSync(path.join(__dirname, '../../src/reflaxe/rust/SupportCrateAdmissionHelperLocator.hx'), 'utf8')
const digest = '0123456789abcdef'.repeat(4)
const refreshed = withHelperDigest(locator, digest)
assert.ok(refreshed.includes(`DARWIN_ARM64_SHA256:String = "${digest}"`))
assert.equal(withHelperDigest(refreshed, digest), refreshed, 'regeneration must be byte-for-byte stable')
assert.equal(refreshed.replace(digest, '<digest>'), locator.replace(/DARWIN_ARM64_SHA256:String = "[0-9a-f]{64}"/, 'DARWIN_ARM64_SHA256:String = "<digest>"'), 'only the generated digest may change')
assert.throws(() => withHelperDigest(locator, 'not-a-digest'), /64 lowercase hexadecimal/)
assert.throws(() => withHelperDigest('', digest), /exactly one/)
assert.throws(() => withHelperDigest(locator + locator, digest), /exactly one/)
const comment = `// DARWIN_ARM64_SHA256:String = "${'a'.repeat(64)}"\n`
assert.equal(withHelperDigest(comment + locator, digest), comment + refreshed, 'commented pins must remain untouched')
const malformed = locator.replace(/DARWIN_ARM64_SHA256:String = "[0-9a-f]{64}"/, 'DARWIN_ARM64_SHA256:String = "invalid"')
assert.throws(() => withHelperDigest(comment + malformed, digest), /exactly one/, 'a comment must not hide a malformed active declaration')
console.log('[support-crate-admission-digest-test] OK')
