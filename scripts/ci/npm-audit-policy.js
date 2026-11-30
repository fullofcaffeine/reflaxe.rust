#!/usr/bin/env node

/**
 * Why: release tooling runs with repository write credentials, so a known
 * vulnerability anywhere in the installed npm graph must stop CI.
 *
 * What: `npm audit` must report zero vulnerabilities. There is no exception list.
 * The previous dated exception covered advisories inside the copy of npm bundled
 * by the unused @semantic-release/npm plugin; package.json now replaces that
 * plugin with tools/semantic-release-npm-disabled, so those files are not
 * installed at all (see docs/release.md).
 *
 * How: parse `npm audit --json` and fail with every reported package, its
 * severity, and its installed paths, so the failure is actionable without
 * rerunning the audit by hand.
 */

const { spawnSync } = require('node:child_process')
const path = require('node:path')

const rootDir = path.resolve(__dirname, '../..')

function evaluateAudit(report) {
  const vulnerabilities = report == null ? null : report.vulnerabilities
  if (vulnerabilities == null || typeof vulnerabilities !== 'object' || Array.isArray(vulnerabilities)) {
    throw new Error('npm audit did not return a vulnerability map')
  }
  const names = Object.keys(vulnerabilities).sort()
  if (names.length === 0) {
    return { total: 0 }
  }
  const lines = names.map((name) => {
    const vulnerability = vulnerabilities[name] || {}
    const nodes = Array.isArray(vulnerability.nodes) ? vulnerability.nodes.join(', ') : '<no installed path>'
    return `  ${name} (${vulnerability.severity || 'unknown severity'}): ${nodes}`
  })
  throw new Error(`npm audit reported ${names.length} vulnerable package(s):\n${lines.join('\n')}`)
}

function run() {
  const audit = spawnSync('npm', ['audit', '--json'], {
    cwd: rootDir,
    encoding: 'utf8',
    maxBuffer: 32 * 1024 * 1024
  })
  if (audit.error != null) {
    throw audit.error
  }

  let report
  try {
    report = JSON.parse(audit.stdout)
  } catch (error) {
    throw new Error(`npm audit returned invalid JSON: ${error.message}`)
  }

  evaluateAudit(report)
  if (audit.status !== 0) {
    throw new Error(`npm audit failed with status ${audit.status} but reported no vulnerable package`)
  }
  console.log('[npm-audit-policy] OK: no known vulnerabilities')
}

if (require.main === module) {
  try {
    run()
  } catch (error) {
    console.error(`[npm-audit-policy] ERROR: ${error.message}`)
    process.exit(1)
  }
}

module.exports = { evaluateAudit }
