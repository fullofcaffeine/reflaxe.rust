#!/usr/bin/env node

const assert = require('assert')
const cp = require('child_process')
const fs = require('fs')
const os = require('os')
const path = require('path')

const repoRoot = path.resolve(__dirname, '..', '..')
const generator = path.join(repoRoot, 'scripts', 'ci', 'generate-semantic-confidence-summary.js')
const sourceManifest = path.join(repoRoot, 'docs', 'public-compatibility-manifest.json')

function writeJson(filePath, value) {
  fs.writeFileSync(filePath, `${JSON.stringify(value, null, 2)}\n`)
}

function generate(manifestPath, outDir) {
  return cp.spawnSync(process.execPath, [
    generator,
    '--write',
    '--out-dir',
    outDir,
    '--compatibility-manifest',
    manifestPath
  ], {
    cwd: repoRoot,
    encoding: 'utf8'
  })
}

function expectFailure(result, pattern) {
  assert.notStrictEqual(result.status, 0, 'semantic-confidence generator unexpectedly succeeded')
  assert.match(`${result.stdout}\n${result.stderr}`, pattern)
}

function operation(report, operationId) {
  for (const group of report.operationCoverage.groups) {
    if (group.operationIds.includes(operationId)) return { ...group, id: operationId }
  }
  assert.fail(`operation coverage must contain ${operationId}`)
}

function main() {
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'semantic-confidence-operations-'))
  try {
    const canonical = JSON.parse(fs.readFileSync(sourceManifest, 'utf8'))
    const manifestPath = path.join(tempRoot, 'public-compatibility-manifest.json')
    const outDir = path.join(tempRoot, 'out')
    writeJson(manifestPath, canonical)

    const baseline = generate(manifestPath, outDir)
    assert.strictEqual(baseline.status, 0, baseline.stderr || baseline.stdout)
    const report = JSON.parse(fs.readFileSync(path.join(outDir, 'semantic-confidence-summary.json'), 'utf8'))
    assert.strictEqual(report.schemaVersion, 2, 'operation coverage must version the report schema')
    assert.strictEqual(
      report.source.publicCompatibilityManifestPath,
      'docs/public-compatibility-manifest.json',
      'the report must name the authoritative operation graph'
    )
    const operationIds = report.operationCoverage.groups.flatMap((entry) => entry.operationIds)
    const portableContractIds = new Set(canonical.contracts
      .filter((entry) => entry.id.startsWith('portable-') && ['candidate', 'admitted'].includes(entry.admission))
      .map((entry) => entry.id))
    const expectedOperationIds = canonical.haxeTypes.flatMap((type) => type.operations
      .filter((entry) => portableContractIds.has(entry.contract))
      .map((entry) => `${type.name}#${entry.id}`))
    assert.strictEqual(operationIds.length, expectedOperationIds.length, 'coverage must contain every portable candidate/admitted operation')
    assert.deepStrictEqual([...operationIds].sort(), [...new Set(expectedOperationIds)].sort(), 'coverage must contain each operation exactly once')
    assert.strictEqual(
      report.operationCoverage.counts.covered + report.operationCoverage.counts.qualified + report.operationCoverage.counts.missing,
      report.operationCoverage.counts.operations,
      'coverage status counts must account for every operation'
    )

    const arrayMap = operation(report, 'ArrayTools#function:map')
    assert.strictEqual(arrayMap.requiredProofClass, 'haxe_semantic_oracle')
    assert.strictEqual(arrayMap.status, 'missing')

    const eventLoopRepeat = operation(report, 'sys.thread.EventLoop#function:repeat')
    assert.strictEqual(eventLoopRepeat.requiredProofClass, 'lifecycle_subprocess')
    assert.strictEqual(eventLoopRepeat.status, 'covered')
    assert(eventLoopRepeat.satisfiedBy.includes('test:thread-event-loop-lifecycle'))

    const tlsLoad = operation(report, 'sys.ssl.Certificate#function:loadFile')
    assert.strictEqual(tlsLoad.requiredProofClass, 'platform_qualification')
    assert.strictEqual(tlsLoad.status, 'qualified')
    assert.match(tlsLoad.qualification, /environment|platform|certificate/i)

    const exceptionMessage = operation(report, 'haxe.Exception#field:message')
    assert.strictEqual(exceptionMessage.requiredProofClass, 'explicit_qualification')
    assert.strictEqual(exceptionMessage.status, 'qualified')

    const inputRead = operation(report, 'haxe.io.Input#function:read')
    assert.strictEqual(inputRead.requiredProofClass, 'explicit_qualification')
    assert.strictEqual(inputRead.status, 'qualified')

    const objectMapGet = operation(report, 'haxe.ds.ObjectMap#function:get')
    assert.strictEqual(objectMapGet.requiredProofClass, 'explicit_qualification')
    assert.strictEqual(objectMapGet.status, 'qualified')

    const int64Add = operation(report, 'haxe.Int64#function:add')
    assert.strictEqual(int64Add.status, 'covered')
    assert(int64Add.satisfiedBy.includes('file:test/semantic_diff/int64_parity'))
    assert.strictEqual(operation(report, 'haxe.Int64#function:or').status, 'missing')

    const jsonStringify = operation(report, 'haxe.Json#function:stringify')
    assert.strictEqual(jsonStringify.status, 'covered')
    assert(jsonStringify.satisfiedBy.includes('file:test/semantic_diff/json_stringify_replacer'))
    assert.strictEqual(operation(report, 'haxe.Json#function:parse').status, 'missing')

    const sysGetEnv = operation(report, 'Sys#function:getEnv')
    assert.strictEqual(sysGetEnv.requiredProofClass, 'haxe_semantic_oracle')
    assert.strictEqual(sysGetEnv.status, 'covered')
    assert(sysGetEnv.satisfiedBy.includes('file:test/semantic_diff/sys_getenv_null'))

    const admittedWithoutProof = structuredClone(canonical)
    admittedWithoutProof.contracts.find((entry) => entry.id === 'portable-core').admission = 'admitted'
    admittedWithoutProof.contracts.find((entry) => entry.id === 'portable-core').admissionRecord = 'bead:haxe_rust-ykls.11'
    const admittedPath = path.join(tempRoot, 'admitted-without-proof.json')
    writeJson(admittedPath, admittedWithoutProof)
    expectFailure(generate(admittedPath, path.join(tempRoot, 'admitted-out')), /admitted operation ArrayTools#function:map requires haxe_semantic_oracle/)

    const missingPolicy = structuredClone(canonical)
    delete missingPolicy.contracts.find((entry) => entry.id === 'portable-tls').operationEvidenceRequirement
    const missingPolicyPath = path.join(tempRoot, 'missing-policy.json')
    writeJson(missingPolicyPath, missingPolicy)
    expectFailure(generate(missingPolicyPath, path.join(tempRoot, 'missing-policy-out')), /portable-tls.*operationEvidenceRequirement/)

    const falseSemanticEvidence = structuredClone(canonical)
    falseSemanticEvidence.evidence.find((entry) => entry.id === 'test:public-compatibility').proofClasses.push('haxe_semantic_oracle')
    const falseSemanticPath = path.join(tempRoot, 'false-semantic-evidence.json')
    writeJson(falseSemanticPath, falseSemanticEvidence)
    expectFailure(
      generate(falseSemanticPath, path.join(tempRoot, 'false-semantic-out')),
      /test:public-compatibility at level structural cannot declare haxe_semantic_oracle/
    )

    const weakenedRequirement = structuredClone(canonical)
    const arrayTools = weakenedRequirement.haxeTypes.find((entry) => entry.name === 'ArrayTools')
    arrayTools.operations.find((entry) => entry.id === 'function:map').requiredProofClass = 'compile_shape'
    const weakenedRequirementPath = path.join(tempRoot, 'weakened-requirement.json')
    writeJson(weakenedRequirementPath, weakenedRequirement)
    expectFailure(
      generate(weakenedRequirementPath, path.join(tempRoot, 'weakened-requirement-out')),
      /ArrayTools#function:map.requiredProofClass compile_shape is not allowed/
    )

    console.log('[semantic-confidence-operation-coverage-test] OK')
  } finally {
    fs.rmSync(tempRoot, { recursive: true, force: true })
  }
}

main()
