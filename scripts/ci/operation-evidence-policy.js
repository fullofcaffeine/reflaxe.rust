const fs = require('fs')
const path = require('path')

const checkedPolicyRelativePath = 'docs/operation-evidence-policy.json'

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
    command: ['node', 'test/scripts/public-compatibility-manifest.test.js'],
    proofClasses: ['compile_shape']
  }],
  ['portable-sys-failure', {
    evidenceId: 'test:portable-sys-failures',
    kind: 'npm-script',
    level: 'target-runtime',
    script: 'test:portable-sys-failures',
    command: ['python3', 'scripts/ci/check-portable-sys-failures.py'],
    proofClasses: ['target_runtime_failure']
  }],
  ['thread-event-loop-lifecycle', {
    evidenceId: 'test:thread-event-loop-lifecycle',
    kind: 'npm-script',
    level: 'target-runtime',
    script: 'test:thread-event-loop-lifecycle',
    command: ['python3', 'scripts/ci/check-thread-event-loop-lifecycle.py'],
    proofClasses: ['target_runtime_behavior', 'lifecycle_subprocess']
  }]
])

const checkedScriptCommands = new Map([
  ['test:portable-sys-failures', 'python3 scripts/ci/check-portable-sys-failures.py'],
  ['test:public-compatibility', 'node test/scripts/public-compatibility-manifest.test.js'],
  ['test:semantic-diff', 'python3 test/run-semantic-diff.py'],
  ['test:thread-event-loop-lifecycle', 'python3 scripts/ci/check-thread-event-loop-lifecycle.py']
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

function sameJson(left, right) {
  return JSON.stringify(left) === JSON.stringify(right)
}

function requirePolicyMatch(actual, expected, label) {
  if (!sameJson(actual, expected)) fail(`${label} does not match checked policy`)
}

function requireCanonicalSemanticCase(caseId) {
  if (typeof caseId !== 'string' || !/^[A-Za-z0-9_-]+$/.test(caseId)) {
    fail('semantic-diff adapter case must be one canonical directory name')
  }
  return caseId
}

function readCheckedPolicy(repoRoot, policyOverride) {
  const policyPath = path.join(repoRoot, checkedPolicyRelativePath)
  const policy = policyOverride || JSON.parse(fs.readFileSync(policyPath, 'utf8'))
  if (policy.schemaVersion !== 1) fail(`${checkedPolicyRelativePath} must use schemaVersion 1`)
  for (const field of [
    'contractRequirements',
    'portableTypeContracts',
    'evidenceScopes',
    'operationAdditionalRequirements',
    'operationContractExceptions'
  ]) {
    if (!Array.isArray(policy[field])) fail(`${checkedPolicyRelativePath}.${field} must be an array`)
  }
  return policy
}

function indexOperations(manifest) {
  const operations = new Map()
  for (const type of manifest.haxeTypes) {
    for (const operation of type.operations || []) {
      operations.set(`${type.name}#${operation.id}`, operation)
    }
  }
  return operations
}

function indexOperationOwners(manifest) {
  const owners = new Map()
  for (const type of manifest.haxeTypes) {
    for (const operation of type.operations || []) owners.set(`${type.name}#${operation.id}`, type)
  }
  return owners
}

function validateAdapterCommands(packageJson) {
  if (packageJson == null || typeof packageJson !== 'object' || packageJson.scripts == null) {
    fail('package.json must contain scripts for checked evidence adapters')
  }
  for (const [script, command] of checkedScriptCommands) {
    if (packageJson.scripts[script] !== command) fail(`${script} command does not match checked adapter`)
  }
}

/**
 * Why:
 * A public manifest is easy to refresh and review, but coordinated edits inside that one file must
 * not be able to invent executable proof or remove an admitted surface.
 *
 * What:
 * Projects the checked evidence policy onto the public compatibility manifest. The policy owns the
 * small admission-sensitive set: portable type membership, proof requirements, evidence scopes,
 * exact member exceptions, and operation-specific additional obligations.
 *
 * How:
 * Refresh callers use this function to generate those fields. Validation separately compares the
 * checked projection byte-for-byte, so hand edits to the generated manifest fail closed.
 */
function applyCheckedPolicy(manifest, repoRoot, policyOverride) {
  const policy = readCheckedPolicy(repoRoot, policyOverride)
  const contracts = new Map(manifest.contracts.map((entry) => [entry.id, entry]))
  const types = new Map(manifest.haxeTypes.map((entry) => [entry.name, entry]))
  const evidence = new Map(manifest.evidence.map((entry) => [entry.id, entry]))
  const operations = indexOperations(manifest)

  const requirementsByContract = new Map(policy.contractRequirements
    .map((entry) => [entry.contractId, entry.requiredProofClasses]))
  const exceptionsByContract = new Map()
  for (const exception of policy.operationContractExceptions) {
    const entries = exceptionsByContract.get(exception.sourceContract) || []
    entries.push({
      operationId: exception.operationId,
      targetContract: exception.targetContract,
      reason: exception.reason
    })
    exceptionsByContract.set(exception.sourceContract, entries)
  }
  for (const contract of manifest.contracts) {
    const requiredProofClasses = requirementsByContract.get(contract.id)
    if (requiredProofClasses == null) delete contract.operationEvidenceRequirement
    else contract.operationEvidenceRequirement = { requiredProofClasses }
    const exceptions = exceptionsByContract.get(contract.id)
    if (exceptions == null) delete contract.operationContractExceptions
    else contract.operationContractExceptions = exceptions
  }
  for (const requirement of policy.contractRequirements) {
    const contract = contracts.get(requirement.contractId)
    if (contract == null) fail(`checked policy references missing contract ${requirement.contractId}`)
  }
  for (const exception of policy.operationContractExceptions) {
    const contract = contracts.get(exception.sourceContract)
    if (contract == null) fail(`checked policy references missing exception source ${exception.sourceContract}`)
  }

  for (const membership of policy.portableTypeContracts) {
    const type = types.get(membership.typeName)
    if (type == null) fail(`checked policy references missing type ${membership.typeName}`)
    type.contract = membership.contractId
  }

  const scopesByEvidence = new Map(policy.evidenceScopes.map((scope) => [scope.evidenceId, scope]))
  for (const entry of manifest.evidence) {
    const scope = scopesByEvidence.get(entry.id)
    if (scope == null) delete entry.operationEvidence
    else {
      entry.operationEvidence = {
        adapter: scope.adapter,
        ...(scope.case == null ? {} : { case: scope.case }),
        operationIds: scope.operationIds
      }
    }
  }
  for (const scope of policy.evidenceScopes) {
    const entry = evidence.get(scope.evidenceId)
    if (entry == null) fail(`checked policy references missing evidence ${scope.evidenceId}`)
  }

  const additionalByOperation = new Map(policy.operationAdditionalRequirements
    .map((entry) => [entry.operationId, entry.requiredProofClasses]))
  for (const [operationId, operation] of operations) {
    const requiredProofClasses = additionalByOperation.get(operationId)
    if (requiredProofClasses == null) delete operation.additionalProofClasses
    else operation.additionalProofClasses = requiredProofClasses
  }
  for (const requirement of policy.operationAdditionalRequirements) {
    const operation = operations.get(requirement.operationId)
    if (operation == null) fail(`checked policy references missing operation ${requirement.operationId}`)
  }
  const proofEvidenceByOperation = new Map()
  for (const scope of policy.evidenceScopes) {
    for (const operationId of scope.operationIds) {
      if (!operations.has(operationId)) fail(`checked evidence ${scope.evidenceId} claims missing operation ${operationId}`)
      const evidenceIds = proofEvidenceByOperation.get(operationId) || []
      evidenceIds.push(scope.evidenceId)
      proofEvidenceByOperation.set(operationId, evidenceIds)
    }
  }
  for (const [operationId, operation] of operations) {
    const evidenceIds = proofEvidenceByOperation.get(operationId)
    if (evidenceIds == null) delete operation.proofEvidenceIds
    else operation.proofEvidenceIds = evidenceIds.sort()
  }
  return manifest
}

function validateCheckedPolicyProjection(manifest, repoRoot, policyOverride) {
  const policy = readCheckedPolicy(repoRoot, policyOverride)
  const contracts = new Map(manifest.contracts.map((entry) => [entry.id, entry]))
  const types = new Map(manifest.haxeTypes.map((entry) => [entry.name, entry]))
  const evidence = new Map(manifest.evidence.map((entry) => [entry.id, entry]))
  const operations = indexOperations(manifest)
  const operationOwners = indexOperationOwners(manifest)

  const policyContractIds = new Set()
  for (const requirement of policy.contractRequirements) {
    if (policyContractIds.has(requirement.contractId)) fail(`duplicate checked contract requirement ${requirement.contractId}`)
    policyContractIds.add(requirement.contractId)
    requireSortedUniqueStrings(requirement.requiredProofClasses, `${requirement.contractId} checked requiredProofClasses`)
    const contract = contracts.get(requirement.contractId)
    if (contract == null || !portableContract(contract)) fail(`${requirement.contractId} checked portable contract is missing or not active`)
    requirePolicyMatch(
      contract.operationEvidenceRequirement?.requiredProofClasses,
      requirement.requiredProofClasses,
      `${requirement.contractId} requiredProofClasses`
    )
  }
  for (const contract of manifest.contracts.filter(portableContract)) {
    if (!policyContractIds.has(contract.id)) fail(`${contract.id} has no checked contract requirement policy`)
  }

  const policyTypeNames = new Set()
  for (const membership of policy.portableTypeContracts) {
    if (policyTypeNames.has(membership.typeName)) fail(`duplicate checked portable type ${membership.typeName}`)
    policyTypeNames.add(membership.typeName)
    const type = types.get(membership.typeName)
    if (type == null) fail(`checked portable type ${membership.typeName} is missing`)
    if (!policyContractIds.has(membership.contractId)) {
      fail(`${membership.typeName} checked membership contract ${membership.contractId} is not active and proof-bearing`)
    }
    requirePolicyMatch(type.contract, membership.contractId, `${membership.typeName} contract`)
  }
  for (const type of manifest.haxeTypes) {
    if (policyContractIds.has(type.contract) && !policyTypeNames.has(type.name)) {
      fail(`${type.name} has portable contract ${type.contract} without checked type membership`)
    }
  }

  const policyEvidenceIds = new Set()
  for (const scope of policy.evidenceScopes) {
    if (policyEvidenceIds.has(scope.evidenceId)) fail(`duplicate checked evidence scope ${scope.evidenceId}`)
    policyEvidenceIds.add(scope.evidenceId)
    requireSortedUniqueStrings(scope.operationIds, `${scope.evidenceId} checked operationIds`)
    const entry = evidence.get(scope.evidenceId)
    if (entry == null) fail(`checked evidence ${scope.evidenceId} is missing`)
    for (const operationId of scope.operationIds) {
      const operation = operations.get(operationId)
      const owner = operationOwners.get(operationId)
      const effectiveContract = operation == null ? null : contracts.get(operation.contract)
      if (owner == null
        || !policyTypeNames.has(owner.name)
        || effectiveContract == null
        || !policyContractIds.has(effectiveContract.id)
        || !portableContract(effectiveContract)) {
        fail(`${scope.evidenceId} evidence scope targets excluded or inactive ${operationId}`)
      }
    }
    requirePolicyMatch(entry.operationEvidence, {
      adapter: scope.adapter,
      ...(scope.case == null ? {} : { case: scope.case }),
      operationIds: scope.operationIds
    }, `${scope.evidenceId} operationEvidence`)
  }
  for (const entry of manifest.evidence) {
    if (entry.operationEvidence != null && !policyEvidenceIds.has(entry.id)) {
      fail(`${entry.id} has operationEvidence without a checked policy scope`)
    }
  }

  const additionalByOperation = new Map()
  for (const requirement of policy.operationAdditionalRequirements) {
    if (additionalByOperation.has(requirement.operationId)) fail(`duplicate checked additional requirement ${requirement.operationId}`)
    requireSortedUniqueStrings(requirement.requiredProofClasses, `${requirement.operationId} checked additionalProofClasses`)
    const operation = operations.get(requirement.operationId)
    const owner = operationOwners.get(requirement.operationId)
    const effectiveContract = operation == null ? null : contracts.get(operation.contract)
    if (owner == null
      || !policyTypeNames.has(owner.name)
      || effectiveContract == null
      || !policyContractIds.has(effectiveContract.id)
      || !portableContract(effectiveContract)) {
      fail(`${requirement.operationId} additional requirement targets an excluded or inactive operation`)
    }
    additionalByOperation.set(requirement.operationId, requirement.requiredProofClasses)
  }
  for (const [operationId, operation] of operations) {
    const expected = additionalByOperation.get(operationId)
    if (expected == null && operation.additionalProofClasses != null) {
      fail(`${operationId} additionalProofClasses has no checked policy`)
    }
    if (expected != null) requirePolicyMatch(operation.additionalProofClasses, expected, `${operationId} additionalProofClasses`)
  }

  const actualExceptions = manifest.contracts.flatMap((contract) => (contract.operationContractExceptions || [])
    .map((entry) => ({ sourceContract: contract.id, ...entry })))
    .sort((left, right) => left.operationId.localeCompare(right.operationId))
  requirePolicyMatch(actualExceptions, policy.operationContractExceptions, 'operationContractExceptions')
  return policy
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
    requireCanonicalSemanticCase(declaration.case)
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
      operationIds: declaration.operationIds,
      command: ['python3', 'test/run-semantic-diff.py', '--evidence-case', declaration.case]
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
  return {
    proofClasses: adapter.proofClasses,
    operationIds: declaration.operationIds,
    command: adapter.command
  }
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
function buildOperationCoverage(manifest, repoRoot, policyOverride) {
  if (manifest.schemaVersion !== 2) fail('public compatibility manifest must use schemaVersion 2')
  if (!Array.isArray(manifest.contracts) || !Array.isArray(manifest.haxeTypes) || !Array.isArray(manifest.evidence)) {
    fail('public compatibility manifest must contain contracts, haxeTypes, and evidence arrays')
  }

  validateAdapterCommands(JSON.parse(fs.readFileSync(path.join(repoRoot, 'package.json'), 'utf8')))
  const checkedPolicy = validateCheckedPolicyProjection(manifest, repoRoot, policyOverride)
  const contractsById = new Map(manifest.contracts.map((entry) => [entry.id, entry]))
  const portableContracts = manifest.contracts.filter(portableContract)
  const portableContractIds = new Set(portableContracts.map((entry) => entry.id))
  const portableTypeNames = new Set(checkedPolicy.portableTypeContracts.map((entry) => entry.typeName))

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
  const consumedAdditionalRequirements = new Set()
  for (const type of manifest.haxeTypes) {
    if (!portableTypeNames.has(type.name)) continue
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
        consumedAdditionalRequirements.add(id)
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
  for (const requirement of checkedPolicy.operationAdditionalRequirements) {
    if (!consumedAdditionalRequirements.has(requirement.operationId)) {
      fail(`${requirement.operationId} checked additional requirement was not consumed by coverage`)
    }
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
    evidenceExecutions: Array.from(claimsByEvidence, ([evidenceId, claim]) => ({
      evidenceId,
      command: claim.command
    })).sort((left, right) => left.evidenceId.localeCompare(right.evidenceId)),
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
  applyCheckedPolicy,
  buildOperationCoverage,
  proofClasses,
  requireCanonicalSemanticCase,
  validateAdapterCommands,
  validateCheckedPolicyProjection
}
