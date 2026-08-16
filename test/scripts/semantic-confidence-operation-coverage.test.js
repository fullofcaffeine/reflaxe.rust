#!/usr/bin/env node

const assert = require('assert')
const cp = require('child_process')
const fs = require('fs')
const os = require('os')
const path = require('path')

const repoRoot = path.resolve(__dirname, '..', '..')
const generator = path.join(repoRoot, 'scripts', 'ci', 'generate-semantic-confidence-summary.js')
const sourceManifest = path.join(repoRoot, 'docs', 'public-compatibility-manifest.json')
const sourcePolicy = path.join(repoRoot, 'docs', 'operation-evidence-policy.json')
const {
  applyCheckedPolicy,
  buildOperationCoverage,
  requireCanonicalSemanticCase,
  validateAdapterCommands
} = require(path.join(repoRoot, 'scripts', 'ci', 'operation-evidence-policy.js'))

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

function evidenceFor(operationGroup, proofClass) {
  return operationGroup.proofEvidence.find((entry) => entry.proofClass === proofClass)?.evidenceIds || []
}

function main() {
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'semantic-confidence-operations-'))
  try {
    const canonical = JSON.parse(fs.readFileSync(sourceManifest, 'utf8'))
    const canonicalPolicy = JSON.parse(fs.readFileSync(sourcePolicy, 'utf8'))
    const manifestPath = path.join(tempRoot, 'public-compatibility-manifest.json')
    const outDir = path.join(tempRoot, 'out')
    writeJson(manifestPath, canonical)

    const baseline = generate(manifestPath, outDir)
    assert.strictEqual(baseline.status, 0, baseline.stderr || baseline.stdout)
    const report = JSON.parse(fs.readFileSync(path.join(outDir, 'semantic-confidence-summary.json'), 'utf8'))
    assert.strictEqual(report.schemaVersion, 3, 'additive proof sets and reviewed exclusions must version the report schema')
    assert.strictEqual(
      report.source.publicCompatibilityManifestPath,
      'docs/public-compatibility-manifest.json',
      'the report must name the authoritative operation graph'
    )
    assert.strictEqual(
      report.source.operationEvidencePolicyPath,
      'docs/operation-evidence-policy.json',
      'the report must name the checked admission-sensitive policy'
    )
    const operationIds = report.operationCoverage.groups.flatMap((entry) => entry.operationIds)
    const portableTypeNames = new Set(canonicalPolicy.portableTypeContracts.map((entry) => entry.typeName))
    const expectedOperationIds = canonical.haxeTypes
      .filter((type) => portableTypeNames.has(type.name))
      .flatMap((type) => type.operations.map((entry) => `${type.name}#${entry.id}`))
    assert.strictEqual(operationIds.length, expectedOperationIds.length, 'coverage must contain every operation exposed by a portable candidate/admitted type')
    assert.deepStrictEqual([...operationIds].sort(), [...new Set(expectedOperationIds)].sort(), 'coverage must contain each operation exactly once')
    assert.strictEqual(
      report.operationCoverage.counts.covered + report.operationCoverage.counts.missing + report.operationCoverage.counts.excluded,
      report.operationCoverage.counts.operations,
      'coverage status counts must account for every operation'
    )
    assert.deepStrictEqual(
      report.operationCoverage.evidenceExecutions.find((entry) => entry.evidenceId === 'file:test/semantic_diff/int64_parity').command,
      ['python3', 'test/run-semantic-diff.py', '--evidence-case', 'int64_parity'],
      'semantic evidence must expose one exact executable case command'
    )
    assert.deepStrictEqual(
      report.operationCoverage.evidenceExecutions.find((entry) => entry.evidenceId === 'test:thread-event-loop-lifecycle').command,
      ['python3', 'scripts/ci/check-thread-event-loop-lifecycle.py'],
      'fixed evidence must expose its direct runner command without npm lifecycle hooks'
    )
    assert.deepStrictEqual(
      report.operationCoverage.evidenceExecutions.find((entry) => entry.evidenceId === 'test:portable-sys-failures').command,
      ['python3', 'scripts/ci/check-portable-sys-failures.py'],
      'portable Sys evidence must expose its direct runner command without npm lifecycle hooks'
    )
    assert.deepStrictEqual(
      report.operationCoverage.evidenceExecutions.find((entry) => entry.evidenceId === 'test:public-compatibility').command,
      ['node', 'test/scripts/public-compatibility-manifest.test.js'],
      'public compatibility evidence must expose its direct runner command without npm lifecycle hooks'
    )

    const arrayMap = operation(report, 'ArrayTools#function:map')
    assert.deepStrictEqual(arrayMap.requiredProofClasses, ['haxe_semantic_oracle'])
    assert.deepStrictEqual(arrayMap.missingProofClasses, ['haxe_semantic_oracle'])
    assert.strictEqual(arrayMap.status, 'missing')

    const eventLoopRepeat = operation(report, 'sys.thread.EventLoop#function:repeat')
    assert.deepStrictEqual(eventLoopRepeat.requiredProofClasses, ['target_runtime_behavior', 'lifecycle_subprocess'])
    assert.strictEqual(eventLoopRepeat.status, 'covered')
    assert(evidenceFor(eventLoopRepeat, 'target_runtime_behavior').includes('test:thread-event-loop-lifecycle'))
    assert(evidenceFor(eventLoopRepeat, 'lifecycle_subprocess').includes('test:thread-event-loop-lifecycle'))

    const tlsLoad = operation(report, 'sys.ssl.Certificate#function:loadFile')
    assert.deepStrictEqual(tlsLoad.requiredProofClasses, ['target_runtime_behavior'])
    assert.strictEqual(tlsLoad.status, 'missing')
    assert.strictEqual(tlsLoad.qualified, true)
    assert.match(tlsLoad.qualification, /environment|platform|certificate/i)

    const exceptionMessage = operation(report, 'haxe.Exception#field:message')
    assert.deepStrictEqual(exceptionMessage.requiredProofClasses, ['haxe_semantic_oracle'])
    assert.strictEqual(exceptionMessage.status, 'missing')
    assert.strictEqual(exceptionMessage.qualified, true)

    const inputRead = operation(report, 'haxe.io.Input#function:read')
    assert.deepStrictEqual(inputRead.requiredProofClasses, ['haxe_semantic_oracle'])
    assert.strictEqual(inputRead.status, 'missing')
    assert.strictEqual(inputRead.qualified, true)

    const objectMapGet = operation(report, 'haxe.ds.ObjectMap#function:get')
    assert.deepStrictEqual(objectMapGet.requiredProofClasses, ['haxe_semantic_oracle'])
    assert.strictEqual(objectMapGet.status, 'missing')
    assert.strictEqual(objectMapGet.qualified, true)

    const int64Add = operation(report, 'haxe.Int64#function:add')
    assert.strictEqual(int64Add.status, 'covered')
    assert(evidenceFor(int64Add, 'haxe_semantic_oracle').includes('file:test/semantic_diff/int64_parity'))
    assert.strictEqual(operation(report, 'haxe.Int64#function:or').status, 'missing')

    const jsonStringify = operation(report, 'haxe.Json#function:stringify')
    assert.strictEqual(jsonStringify.status, 'covered')
    assert(evidenceFor(jsonStringify, 'haxe_semantic_oracle').includes('file:test/semantic_diff/json_stringify_replacer'))
    assert.strictEqual(operation(report, 'haxe.Json#function:parse').status, 'missing')

    const sysGetEnv = operation(report, 'Sys#function:getEnv')
    assert.deepStrictEqual(sysGetEnv.requiredProofClasses, [
      'target_runtime_behavior',
      'haxe_semantic_oracle',
      'target_runtime_failure'
    ])
    assert.strictEqual(sysGetEnv.status, 'covered')
    assert(evidenceFor(sysGetEnv, 'haxe_semantic_oracle').includes('file:test/semantic_diff/sys_getenv_null'))
    assert(evidenceFor(sysGetEnv, 'target_runtime_failure').includes('test:portable-sys-failures'))

    const sysPutEnv = operation(report, 'Sys#function:putEnv')
    assert.strictEqual(sysPutEnv.status, 'excluded')
    assert.strictEqual(sysPutEnv.contract, 'public-experimental')
    assert.match(sysPutEnv.exclusionReason, /concurrent|environment|experimental/i)

    const admittedWithoutProof = structuredClone(canonical)
    admittedWithoutProof.contracts.find((entry) => entry.id === 'portable-core').admission = 'admitted'
    admittedWithoutProof.contracts.find((entry) => entry.id === 'portable-core').admissionRecord = 'bead:haxe_rust-ykls.11'
    const admittedPath = path.join(tempRoot, 'admitted-without-proof.json')
    writeJson(admittedPath, admittedWithoutProof)
    expectFailure(generate(admittedPath, path.join(tempRoot, 'admitted-out')), /admitted operation ArrayTools#function:map is missing haxe_semantic_oracle/)

    const admittedQualification = structuredClone(canonical)
    const admittedIo = admittedQualification.contracts.find((entry) => entry.id === 'portable-io-core')
    admittedIo.admission = 'admitted'
    admittedIo.admissionRecord = 'bead:haxe_rust-ykls.11'
    const admittedQualificationPath = path.join(tempRoot, 'admitted-qualification.json')
    writeJson(admittedQualificationPath, admittedQualification)
    expectFailure(
      generate(admittedQualificationPath, path.join(tempRoot, 'admitted-qualification-out')),
      /admitted operation haxe\.io\..* is missing haxe_semantic_oracle/
    )

    const missingPolicy = structuredClone(canonical)
    delete missingPolicy.contracts.find((entry) => entry.id === 'portable-tls').operationEvidenceRequirement
    const missingPolicyPath = path.join(tempRoot, 'missing-policy.json')
    writeJson(missingPolicyPath, missingPolicy)
    expectFailure(generate(missingPolicyPath, path.join(tempRoot, 'missing-policy-out')), /portable-tls requiredProofClasses does not match checked policy/)

    const wrongOperationEvidence = structuredClone(canonical)
    const wrongDate = wrongOperationEvidence.haxeTypes.find((entry) => entry.name === 'Date')
    const wrongDateGetTime = wrongDate.operations.find((entry) => entry.id === 'function:getTime')
    wrongDateGetTime.evidenceIds.push('file:test/semantic_diff/sys_getenv_null')
    wrongDateGetTime.evidenceIds.sort()
    wrongDateGetTime.proofEvidenceIds = [
      'file:test/semantic_diff/sys_getenv_null'
    ]
    const wrongOperationEvidencePath = path.join(tempRoot, 'wrong-operation-evidence.json')
    writeJson(wrongOperationEvidencePath, wrongOperationEvidence)
    expectFailure(
      generate(wrongOperationEvidencePath, path.join(tempRoot, 'wrong-operation-evidence-out')),
      /sys_getenv_null does not claim Date#function:getTime/
    )

    const relabeledStructuralEvidence = structuredClone(canonical)
    const structuralEvidence = relabeledStructuralEvidence.evidence.find((entry) => entry.id === 'test:public-compatibility')
    structuralEvidence.operationEvidence.adapter = 'semantic-diff'
    structuralEvidence.operationEvidence.case = 'sys_getenv_null'
    const relabeledStructuralEvidencePath = path.join(tempRoot, 'relabeled-structural-evidence.json')
    writeJson(relabeledStructuralEvidencePath, relabeledStructuralEvidence)
    expectFailure(
      generate(relabeledStructuralEvidencePath, path.join(tempRoot, 'relabeled-structural-evidence-out')),
      /test:public-compatibility operationEvidence does not match checked policy/
    )

    const hiddenOperation = structuredClone(canonical)
    hiddenOperation.haxeTypes.find((entry) => entry.name === 'Date')
      .operations.find((entry) => entry.id === 'function:getTime').contract = 'public-experimental'
    const hiddenOperationPath = path.join(tempRoot, 'hidden-operation.json')
    writeJson(hiddenOperationPath, hiddenOperation)
    expectFailure(
      generate(hiddenOperationPath, path.join(tempRoot, 'hidden-operation-out')),
      /Date#function:getTime contract override.*not declared by portable-core/
    )

    const weakenedContract = structuredClone(canonical)
    weakenedContract.haxeTypes.find((entry) => entry.name === 'Date')
      .operations.find((entry) => entry.id === 'function:getTime').contract = 'portable-call-stack-shape'
    const weakenedContractPath = path.join(tempRoot, 'weakened-contract.json')
    writeJson(weakenedContractPath, weakenedContract)
    expectFailure(
      generate(weakenedContractPath, path.join(tempRoot, 'weakened-contract-out')),
      /Date#function:getTime contract override.*not declared by portable-core/
    )

    const missingIndependentProof = structuredClone(canonical)
    missingIndependentProof.contracts.push({
      id: 'portable-getenv-test',
      class: 'stable-candidate',
      status: 'active',
      qualification: 'Synthetic mutation contract for one operation.',
      protectedContract: ['Sys.getEnv mutation'],
      exclusions: [],
      admission: 'admitted',
      admissionRecord: 'bead:haxe_rust-ykls.11',
      evidenceIds: [
        'file:test/semantic_diff/sys_getenv_null',
        'test:portable-sys-failures',
        'test:public-compatibility'
      ],
      operationEvidenceRequirement: {
        requiredProofClasses: ['target_runtime_behavior']
      }
    })
    missingIndependentProof.contracts.find((entry) => entry.id === 'portable-sys-core')
      .operationContractExceptions.push({
        operationId: 'Sys#function:getEnv',
        targetContract: 'portable-getenv-test',
        reason: 'Synthetic exact-operation admission mutation.'
      })
    const getEnv = missingIndependentProof.haxeTypes.find((entry) => entry.name === 'Sys')
      .operations.find((entry) => entry.id === 'function:getEnv')
    getEnv.contract = 'portable-getenv-test'
    getEnv.proofEvidenceIds = getEnv.proofEvidenceIds.filter((entry) => entry !== 'test:portable-sys-failures')
    missingIndependentProof.evidence.find((entry) => entry.id === 'test:portable-sys-failures')
      .operationEvidence.operationIds = missingIndependentProof.evidence
        .find((entry) => entry.id === 'test:portable-sys-failures')
        .operationEvidence.operationIds.filter((entry) => entry !== 'Sys#function:getEnv')
    const missingIndependentProofPath = path.join(tempRoot, 'missing-independent-proof.json')
    writeJson(missingIndependentProofPath, missingIndependentProof)
    expectFailure(
      generate(missingIndependentProofPath, path.join(tempRoot, 'missing-independent-proof-out')),
      /portable-getenv-test has no checked contract requirement policy/
    )

    const coordinatedWrongScope = structuredClone(canonical)
    coordinatedWrongScope.evidence.find((entry) => entry.id === 'file:test/semantic_diff/int64_parity')
      .operationEvidence.operationIds.push('Date#function:getTime')
    coordinatedWrongScope.evidence.find((entry) => entry.id === 'file:test/semantic_diff/int64_parity')
      .operationEvidence.operationIds.sort()
    const coordinatedDateGetTime = coordinatedWrongScope.haxeTypes.find((entry) => entry.name === 'Date')
      .operations.find((entry) => entry.id === 'function:getTime')
    coordinatedDateGetTime.evidenceIds.push('file:test/semantic_diff/int64_parity')
    coordinatedDateGetTime.evidenceIds.sort()
    coordinatedDateGetTime.proofEvidenceIds = ['file:test/semantic_diff/int64_parity']
    const coordinatedWrongScopePath = path.join(tempRoot, 'coordinated-wrong-scope.json')
    writeJson(coordinatedWrongScopePath, coordinatedWrongScope)
    expectFailure(
      generate(coordinatedWrongScopePath, path.join(tempRoot, 'coordinated-wrong-scope-out')),
      /int64_parity operationEvidence does not match checked policy/
    )

    const hiddenPortableType = structuredClone(canonical)
    hiddenPortableType.haxeTypes.find((entry) => entry.name === 'haxe.io.Bytes').contract = 'public-experimental'
    const hiddenPortableTypePath = path.join(tempRoot, 'hidden-portable-type.json')
    writeJson(hiddenPortableTypePath, hiddenPortableType)
    expectFailure(
      generate(hiddenPortableTypePath, path.join(tempRoot, 'hidden-portable-type-out')),
      /haxe\.io\.Bytes contract.*checked policy/
    )

    const deletedAdditionalRequirement = structuredClone(canonical)
    delete deletedAdditionalRequirement.haxeTypes.find((entry) => entry.name === 'sys.thread.EventLoop')
      .operations.find((entry) => entry.id === 'function:cancel').additionalProofClasses
    const deletedAdditionalRequirementPath = path.join(tempRoot, 'deleted-additional-requirement.json')
    writeJson(deletedAdditionalRequirementPath, deletedAdditionalRequirement)
    expectFailure(
      generate(deletedAdditionalRequirementPath, path.join(tempRoot, 'deleted-additional-requirement-out')),
      /sys\.thread\.EventLoop#function:cancel additionalProofClasses.*checked policy/
    )

    assert.throws(
      () => requireCanonicalSemanticCase('sys_getenv_null/../sys_getenv_null'),
      /semantic-diff adapter case must be one canonical directory name/
    )

    const unknownCase = cp.spawnSync('python3', [
      path.join(repoRoot, 'test', 'run-semantic-diff.py'),
      '--case',
      'definitely_not_a_semantic_case'
    ], { cwd: repoRoot, encoding: 'utf8' })
    assert.notStrictEqual(unknownCase.status, 0, 'an explicit unknown semantic case must fail instead of passing as a no-op')
    assert.match(`${unknownCase.stdout}\n${unknownCase.stderr}`, /Unknown semantic diff case/)

    const packageJson = JSON.parse(fs.readFileSync(path.join(repoRoot, 'package.json'), 'utf8'))
    for (const script of [
      'test:public-compatibility',
      'test:portable-sys-failures',
      'test:thread-event-loop-lifecycle',
      'test:semantic-diff'
    ]) {
      const noOpPackage = structuredClone(packageJson)
      noOpPackage.scripts[script] = 'node -e "process.exit(0)"'
      assert.throws(
        () => validateAdapterCommands(noOpPackage),
        new RegExp(`${script.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')} command does not match checked adapter`)
      )
    }

    const lifecycleSidecars = structuredClone(packageJson)
    lifecycleSidecars.scripts['pretest:portable-sys-failures'] = 'node -e "process.exit(0)"'
    lifecycleSidecars.scripts['posttest:portable-sys-failures'] = 'node -e "process.exit(0)"'
    assert.doesNotThrow(
      () => validateAdapterCommands(lifecycleSidecars),
      'npm lifecycle sidecars may exist because authoritative evidence executes the direct runner vector'
    )

    const filteredEvidenceCase = cp.spawnSync('python3', [
      path.join(repoRoot, 'test', 'run-semantic-diff.py'),
      '--evidence-case',
      'int64_parity',
      '--pattern',
      '^$'
    ], { cwd: repoRoot, encoding: 'utf8' })
    assert.notStrictEqual(filteredEvidenceCase.status, 0, 'evidence mode must reject filters that can remove the exact case')
    assert.match(`${filteredEvidenceCase.stdout}\n${filteredEvidenceCase.stderr}`, /evidence-case cannot be combined/)

    const inactiveMembershipPolicy = structuredClone(canonicalPolicy)
    inactiveMembershipPolicy.contractRequirements = inactiveMembershipPolicy.contractRequirements
      .filter((entry) => entry.contractId !== 'portable-net-udp')
    const inactiveMembershipManifest = structuredClone(canonical)
    inactiveMembershipManifest.contracts.find((entry) => entry.id === 'portable-net-udp').admission = 'experimental'
    applyCheckedPolicy(inactiveMembershipManifest, repoRoot, inactiveMembershipPolicy)
    assert.throws(
      () => buildOperationCoverage(inactiveMembershipManifest, repoRoot, inactiveMembershipPolicy),
      /sys\.net\.UdpSocket checked membership contract portable-net-udp is not active and proof-bearing/
    )

    const movedObligationPolicy = structuredClone(canonicalPolicy)
    movedObligationPolicy.operationAdditionalRequirements
      .find((entry) => entry.operationId === 'sys.thread.Thread#function:sendMessage')
      .operationId = 'Sys#function:putEnv'
    movedObligationPolicy.operationAdditionalRequirements.sort((left, right) => left.operationId.localeCompare(right.operationId))
    const movedObligationManifest = applyCheckedPolicy(structuredClone(canonical), repoRoot, movedObligationPolicy)
    assert.throws(
      () => buildOperationCoverage(movedObligationManifest, repoRoot, movedObligationPolicy),
      /Sys#function:putEnv additional requirement targets an excluded or inactive operation/
    )

    const movedEvidencePolicy = structuredClone(canonicalPolicy)
    const lifecycleScope = movedEvidencePolicy.evidenceScopes
      .find((entry) => entry.evidenceId === 'test:thread-event-loop-lifecycle')
    lifecycleScope.operationIds = lifecycleScope.operationIds
      .filter((entry) => entry !== 'sys.thread.EventLoop#function:loop')
    lifecycleScope.operationIds.push('Sys#function:putEnv')
    lifecycleScope.operationIds.sort()
    const movedEvidenceManifest = applyCheckedPolicy(structuredClone(canonical), repoRoot, movedEvidencePolicy)
    assert.throws(
      () => buildOperationCoverage(movedEvidenceManifest, repoRoot, movedEvidencePolicy),
      /test:thread-event-loop-lifecycle evidence scope targets excluded or inactive Sys#function:putEnv/
    )

    console.log('[semantic-confidence-operation-coverage-test] OK')
  } finally {
    fs.rmSync(tempRoot, { recursive: true, force: true })
  }
}

main()
