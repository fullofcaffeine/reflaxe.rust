const assert = require('node:assert')
const fs = require('node:fs')
const path = require('node:path')
const { evaluateAudit } = require('../../scripts/ci/npm-audit-policy')

const rootDir = path.resolve(__dirname, '../..')

// A clean audit passes.
assert.deepStrictEqual(evaluateAudit({ vulnerabilities: {} }), { total: 0 })

// Any finding fails, including moderate ones that the old dated exception accepted, and the
// message names every package with its severity and installed path.
assert.throws(
  () =>
    evaluateAudit({
      vulnerabilities: {
        undici: { severity: 'high', nodes: ['node_modules/npm/node_modules/undici'], via: [] },
        npm: { severity: 'moderate', nodes: ['node_modules/npm'], via: ['undici'] }
      }
    }),
  (error) =>
    /reported 2 vulnerable package/.test(error.message) &&
    /npm \(moderate\): node_modules\/npm/.test(error.message) &&
    /undici \(high\): node_modules\/npm\/node_modules\/undici/.test(error.message)
)

// A malformed report is never treated as clean.
assert.throws(() => evaluateAudit({}), /did not return a vulnerability map/)
assert.throws(() => evaluateAudit({ vulnerabilities: [] }), /did not return a vulnerability map/)

// The unused npm publishing plugin stays replaced by the in-repo placeholder, which is what
// removes npm's bundled dependencies from the installed graph.
const pkg = JSON.parse(fs.readFileSync(path.join(rootDir, 'package.json'), 'utf8'))
assert.strictEqual(pkg.devDependencies['@semantic-release/npm'], 'file:tools/semantic-release-npm-disabled')
assert.strictEqual(pkg.overrides['@semantic-release/npm'], '$@semantic-release/npm')
const lock = JSON.parse(fs.readFileSync(path.join(rootDir, 'package-lock.json'), 'utf8'))
assert.strictEqual(lock.packages['node_modules/@semantic-release/npm'].resolved, 'tools/semantic-release-npm-disabled')
assert.strictEqual(lock.packages['node_modules/npm'], undefined)
assert.throws(() => require('../../tools/semantic-release-npm-disabled'), /npm publishing is disabled/)

// Release configuration must not try to load the placeholder.
const releaseConfig = require('../../release.config.js')
const pluginNames = releaseConfig.plugins.map((plugin) => (Array.isArray(plugin) ? plugin[0] : plugin))
assert.ok(!pluginNames.includes('@semantic-release/npm'))

console.log('[npm-audit-policy.test] OK')
