const fs = require('fs')
const path = require('path')

const proofClasses = new Set([
  'compile_shape',
  'haxe_semantic_oracle',
  'target_runtime_behavior',
  'target_runtime_failure',
  'lifecycle_subprocess'
])

const fixedAdapters = new Map([
  ['public-compatibility-shape', {
    evidenceId: 'test:public-compatibility',
    kind: 'npm-script',
    level: 'structural',
    script: 'test:public-compatibility',
    proofClasses: ['compile_shape']
  }],
  ['portable-sys-failure', {
    evidenceId: 'test:portable-sys-failures',
    kind: 'npm-script',
    level: 'target-runtime',
    script: 'test:portable-sys-failures',
    proofClasses: ['target_runtime_failure']
  }],
  ['thread-event-loop-lifecycle', {
    evidenceId: 'test:thread-event-loop-lifecycle',
    kind: 'npm-script',
    level: 'target-runtime',
    script: 'test:thread-event-loop-lifecycle',
    proofClasses: ['target_runtime_behavior', 'lifecycle_subprocess']
  }]
])

function fail(message) {
  throw new Error(message)
}

function requireSortedUniqueStrings(values, label, allowEmpty = false) {
  if (!Array.isArray(values) || (!allowEmpty && values.length === 0)) fail(`${label} must be a nonempty string array`)
  for (const value of values) {
    if (typeof value !== 'string' || value.trim().length === 0) fail(`${label} must contain nonempty strings`)
  }
  if (new Set(values).size !== values.length) fail(`${label} must not contain duplicates`)
  const sorted = [...values].sort()
  if (values.some((value, index) => value !== sorted[index])) fail(`${label} must be sorted`)
  return values
}

function portableContract(contract) {
  return contract.id.startsWith('portable-') && (contract.admission === 'candidate' || contract.admission === 'admitted')
}

function validateAdapter(entry, repoRoot) {
  const declaration = entry.operationEvidence
  if (declaration == null) return null
  if (typeof declaration !== 'object' || Array.isArray(declaration)) fail(`evidence ${entry.id}.operationEvidence must be an object`)
  requireSortedUniqueStrings(declaration.operationIds, `evidence ${entry.id}.operationEvidence.operationIds`)

  if (declaration.adapter === 'semantic-diff') {
    if (typeof declaration.case !== 'string' || declaration.case.trim().length === 0) {
      fail(`evidence ${entry.id} semantic-diff adapter must declare case`)
    }
    const expectedId = `file:test/semantic_diff/${declaration.case}`
    const expectedPath = `test/semantic_diff/${declaration.case}`
    if (entry.id !== expectedId || entry.kind !== 'file' || entry.path !== expectedPath || entry.level !== 'semantic-runtime') {
      fail(`evidence ${entry.id} semantic-diff adapter must use ${expectedId} at semantic-runtime level`)
    }
    if (!fs.existsSync(path.join(repoRoot, expectedPath, 'Main.hx'))) {
      fail(`evidence ${entry.id} semantic-diff case is not discoverable at ${expectedPath}/Main.hx`)
    }
    return {
      proofClasses: ['target_runtime_behavior', 'haxe_semantic_oracle'],
      operationIds: declaration.operationIds
    }
  }

  const adapter = fixedAdapters.get(declaration.adapter)
  if (adapter == null) fail(`evidence ${entry.id} has unknown operation evidence adapter ${declaration.adapter}`)
  if (declaration.case != null) fail(`evidence ${entry.id} adapter ${declaration.adapter} must not declare case`)
  if (entry.id !== adapter.evidenceId
    || entry.kind !== adapter.kind
    || entry.level !== adapter.level
    || entry.script !== adapter.script) {
    fail(`evidence ${entry.id} does not match fixed adapter ${declaration.adapter}`)
  }
  return { proofClasses: adapter.proofClasses, operationIds: declaration.operationIds }
}

/**
 * Why:
 * Public operations need proof that is both executable and scoped to the exact member. A mutable
 * evidence label or operation contract can otherwise hide a missing behavior behind an unrelated
 * test, a weaker contract, or an exclusion that no reviewer approved.
 *
 * What:
 * Validates reviewed member-contract exceptions, derives proof classes from fixed evidence
 * adapters, enforces reciprocal operation claims, and classifies every operation exposed by a
 * portable candidate/admitted type.
 *
 * How:
 * The containing type decides inventory membership. Its contract may name exact member exceptions
 * with reasons. Contract proof sets are always retained; operation proof sets can only add
 * independent obligations. Qualification is copied as a boundary note and never satisfies proof.
 */
function buildOperationCoverage(manifest, repoRoot) {
  if (manifest.schemaVersion !== 2) fail('public compatibility manifest must use schemaVersion 2')
  if (!Array.isArray(manifest.contracts) || !Array.isArray(manifest.haxeTypes) || !Array.isArray(manifest.evidence)) {
    fail('public compatibility manifest must contain contracts, haxeTypes, and evidence arrays')
  }

  const contractsById = new Map(manifest.contracts.map((entry) => [entry.id, entry]))
  const portableContracts = manifest.contracts.filter(portableContract)
  const portableContractIds = new Set(portableContracts.map((entry) => entry.id))

  for (const contract of portableContracts) {
    const required = contract.operationEvidenceRequirement?.requiredProofClasses
    requireSortedUniqueStrings(required, `${contract.id}.operationEvidenceRequirement.requiredProofClasses`)
    for (const proofClass of required) {
      if (!proofClasses.has(proofClass)) fail(`${contract.id} has invalid required proof class ${proofClass}`)
    }
    if (contract.class === 'qualified-stable-candidate'
      && (typeof contract.qualification !== 'string'
        || contract.qualification.trim().length === 0
        || !Array.isArray(contract.exclusions)
        || contract.exclusions.length === 0)) {
      fail(`${contract.id} qualification requires a nonempty statement and explicit exclusions`)
    }
  }

  const allOperationIds = new Set()
  for (const type of manifest.haxeTypes) {
    for (const operation of type.operations || []) allOperationIds.add(`${type.name}#${operation.id}`)
  }

  const claimsByEvidence = new Map()
  const claimsByOperation = new Map()
  for (const evidence of manifest.evidence) {
    if (evidence.proofClasses != null) fail(`evidence ${evidence.id}.proofClasses is obsolete; use a checked operationEvidence adapter`)
    const claim = validateAdapter(evidence, repoRoot)
    if (claim == null) continue
    claimsByEvidence.set(evidence.id, claim)
    for (const operationId of claim.operationIds) {
      if (!allOperationIds.has(operationId)) fail(`evidence ${evidence.id} claims unknown operation ${operationId}`)
      const claims = claimsByOperation.get(operationId) || []
      claims.push(evidence.id)
      claimsByOperation.set(operationId, claims)
    }
  }

  const exceptionByOperation = new Map()
  for (const contract of portableContracts) {
    for (const exception of contract.operationContractExceptions || []) {
      if (exception == null || typeof exception !== 'object' || Array.isArray(exception)) {
        fail(`${contract.id}.operationContractExceptions must contain objects`)
      }
      if (typeof exception.operationId !== 'string' || typeof exception.targetContract !== 'string'
        || typeof exception.reason !== 'string' || exception.reason.trim().length === 0) {
        fail(`${contract.id}.operationContractExceptions entries require operationId, targetContract, and reason`)
      }
      if (exceptionByOperation.has(exception.operationId)) fail(`duplicate operation contract exception ${exception.operationId}`)
      exceptionByOperation.set(exception.operationId, { ...exception, sourceContract: contract.id, used: false })
    }
  }

  const operations = []
  const seen = new Set()
  for (const type of manifest.haxeTypes) {
    if (!portableContractIds.has(type.contract)) continue
    const sourceContract = contractsById.get(type.contract)
    for (const operation of type.operations || []) {
      const id = `${type.name}#${operation.id}`
      if (seen.has(id)) fail(`duplicate public compatibility operation: ${id}`)
      seen.add(id)
      const targetContract = contractsById.get(operation.contract)
      if (targetContract == null) fail(`${id} references unknown contract ${operation.contract}`)

      if (operation.contract !== type.contract) {
        const exception = exceptionByOperation.get(id)
        if (exception == null || exception.sourceContract !== type.contract || exception.targetContract !== operation.contract) {
          fail(`${id} contract override ${type.contract} -> ${operation.contract} is not declared by ${type.contract}.operationContractExceptions`)
        }
        exception.used = true
      }

      if (!portableContract(targetContract)) {
        const exception = exceptionByOperation.get(id)
        operations.push({
          id,
          sourceContract: sourceContract.id,
          contract: targetContract.id,
          admission: targetContract.admission,
          status: 'excluded',
          qualified: false,
          requiredProofClasses: [],
          missingProofClasses: [],
          proofEvidence: [],
          exclusionReason: exception.reason
        })
        continue
      }

      const requiredProofClasses = [...targetContract.operationEvidenceRequirement.requiredProofClasses]
      if (operation.additionalProofClasses != null) {
        requireSortedUniqueStrings(operation.additionalProofClasses, `${id}.additionalProofClasses`)
      }
      for (const proofClass of operation.additionalProofClasses || []) {
        if (!proofClasses.has(proofClass)) fail(`${id} has invalid additional proof class ${proofClass}`)
        if (!requiredProofClasses.includes(proofClass)) requiredProofClasses.push(proofClass)
      }
      const proofEvidenceIds = operation.proofEvidenceIds || []
      requireSortedUniqueStrings(proofEvidenceIds, `${id}.proofEvidenceIds`, true)
      for (const evidenceId of proofEvidenceIds) {
        if (!(operation.evidenceIds || []).includes(evidenceId)) {
          fail(`${id} proof evidence ${evidenceId} must also appear in evidenceIds`)
        }
      }
      const proofEvidence = []
      const missingProofClasses = []
      for (const proofClass of requiredProofClasses) {
        const evidenceIds = proofEvidenceIds.filter((evidenceId) => {
          const claim = claimsByEvidence.get(evidenceId)
          if (claim == null) fail(`${id} proof evidence ${evidenceId} lacks a checked operationEvidence adapter`)
          if (!claim.operationIds.includes(id)) fail(`evidence ${evidenceId} does not claim ${id}`)
          return claim.proofClasses.includes(proofClass)
        })
        proofEvidence.push({ proofClass, evidenceIds })
        if (evidenceIds.length === 0) missingProofClasses.push(proofClass)
      }
      for (const evidenceId of proofEvidenceIds) {
        const claim = claimsByEvidence.get(evidenceId)
        if (claim == null) fail(`${id} proof evidence ${evidenceId} lacks a checked operationEvidence adapter`)
        if (!claim.operationIds.includes(id)) fail(`evidence ${evidenceId} does not claim ${id}`)
        if (!claim.proofClasses.some((proofClass) => requiredProofClasses.includes(proofClass))) {
          fail(`${id} proof evidence ${evidenceId} does not satisfy any required proof class`)
        }
      }
      for (const evidenceId of claimsByOperation.get(id) || []) {
        if (!proofEvidenceIds.includes(evidenceId)) fail(`evidence ${evidenceId} claims ${id}, but the operation does not cite it in proofEvidenceIds`)
      }

      const qualified = targetContract.class === 'qualified-stable-candidate'
      const status = missingProofClasses.length === 0 ? 'covered' : 'missing'
      if (targetContract.admission === 'admitted' && status === 'missing') {
        fail(`admitted operation ${id} is missing ${missingProofClasses.join(', ')}`)
      }
      operations.push({
        id,
        sourceContract: sourceContract.id,
        contract: targetContract.id,
        admission: targetContract.admission,
        status,
        qualified,
        requiredProofClasses,
        missingProofClasses,
        proofEvidence,
        ...(qualified ? { qualification: targetContract.qualification } : {})
      })
    }
  }

  for (const exception of exceptionByOperation.values()) {
    if (!exception.used) fail(`${exception.sourceContract}.operationContractExceptions contains stale ${exception.operationId}`)
  }
  for (const [operationId, evidenceIds] of claimsByOperation) {
    if (!seen.has(operationId)) fail(`operation evidence ${evidenceIds.join(', ')} claims ${operationId}, which is outside portable type coverage`)
  }
  operations.sort((left, right) => left.id.localeCompare(right.id))

  const grouped = new Map()
  for (const operation of operations) {
    const proofKey = operation.proofEvidence.map((entry) => `${entry.proofClass}:${entry.evidenceIds.join(',')}`).join('|')
    const key = [
      operation.status,
      operation.sourceContract,
      operation.contract,
      operation.admission,
      operation.qualified,
      operation.requiredProofClasses.join(','),
      operation.missingProofClasses.join(','),
      proofKey,
      operation.exclusionReason || ''
    ].join('\u0000')
    let group = grouped.get(key)
    if (group == null) {
      group = {
        status: operation.status,
        sourceContract: operation.sourceContract,
        contract: operation.contract,
        admission: operation.admission,
        qualified: operation.qualified,
        requiredProofClasses: operation.requiredProofClasses,
        missingProofClasses: operation.missingProofClasses,
        proofEvidence: operation.proofEvidence,
        ...(operation.qualification == null ? {} : { qualification: operation.qualification }),
        ...(operation.exclusionReason == null ? {} : { exclusionReason: operation.exclusionReason }),
        operationIds: []
      }
      grouped.set(key, group)
    }
    group.operationIds.push(operation.id)
  }

  return {
    proofClasses: Array.from(proofClasses),
    counts: {
      operations: operations.length,
      covered: operations.filter((entry) => entry.status === 'covered').length,
      missing: operations.filter((entry) => entry.status === 'missing').length,
      excluded: operations.filter((entry) => entry.status === 'excluded').length,
      qualified: operations.filter((entry) => entry.qualified).length,
      qualifiedMissing: operations.filter((entry) => entry.qualified && entry.status === 'missing').length
    },
    groups: Array.from(grouped.values())
  }
}

module.exports = {
  buildOperationCoverage,
  proofClasses
}
