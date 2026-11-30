#!/usr/bin/env node

/**
 * Why:
 * Path-based test selection can look efficient while silently missing the only test that owns a
 * behavior. This observer collects evidence before any test is allowed to leave the PR path.
 *
 * What:
 * It explains which product surfaces and unique owner commands correspond to changed paths. Unknown
 * paths select every surface. The generated report is advisory: it never runs or skips a test.
 *
 * How:
 * Rules, owners, retry state, and quarantine state come from the testing scorecard manifest. Optional
 * measured results add timing and failure yield; absent measurements remain explicitly unavailable.
 */

const fs = require('fs')
const path = require('path')

const repoRoot = path.resolve(__dirname, '..', '..')
const manifestPath = path.join(repoRoot, 'docs', 'testing-surface-scorecards.json')

function fail(message) {
  console.error(`[affected-test-observer] ERROR: ${message}`)
  process.exit(1)
}

function parseArgs(argv) {
  const options = { manifest: manifestPath }
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index]
    const next = () => {
      index += 1
      if (!argv[index]) fail(`${arg} requires a path`)
      return path.resolve(argv[index])
    }
    if (arg === '--manifest') options.manifest = next()
    else if (arg === '--changed-files') options.changedFiles = next()
    else if (arg === '--results') options.results = next()
    else if (arg === '--output') options.output = next()
    else fail(`unknown argument: ${arg}`)
  }
  if (!options.changedFiles || !options.output) fail('--changed-files and --output are required')
  return options
}

function readJson(file, label) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'))
  } catch (error) {
    fail(`cannot read ${label}: ${error.message}`)
  }
}

function owners(surface) {
  return [...surface.focusedOwners, ...surface.verticalOwners, ...(surface.systemOwners || [])]
}

function uniqueCommands(items) {
  return [...new Set(items.map((owner) => owner.command))].sort()
}

function validateResults(results) {
  for (const group of ['selected', 'full']) {
    if (!results[group] || !Number.isFinite(results[group].durationMs) || results[group].durationMs < 0)
      fail(`results.${group}.durationMs must be a non-negative number`)
    if (!Array.isArray(results[group].failedCommands) || !results[group].failedCommands.every((value) => typeof value === 'string'))
      fail(`results.${group}.failedCommands must be an array of command strings`)
    if (results[group].surfaceDurationsMs !== undefined) {
      if (!results[group].surfaceDurationsMs || typeof results[group].surfaceDurationsMs !== 'object' ||
          Object.values(results[group].surfaceDurationsMs).some((value) => !Number.isFinite(value) || value < 0))
        fail(`results.${group}.surfaceDurationsMs must map surface IDs to non-negative numbers`)
    }
  }
}

const options = parseArgs(process.argv.slice(2))
const manifest = readJson(options.manifest, 'manifest')
const policy = manifest.affectedTestObservation
if (!policy || policy.mode !== 'report-only' || policy.selectionEffect !== 'none')
  fail('manifest must define a report-only policy with no selection effect')

const changedPaths = [...new Set(fs.readFileSync(options.changedFiles, 'utf8')
  .split(/\r?\n/).map((value) => value.trim()).filter(Boolean))].sort()
const matched = []
const nonProductMatches = []
const selectedIds = new Set()
for (const changedPath of changedPaths) {
  for (const rule of policy.nonProductPathRules) {
    if (rule.prefixes.some((prefix) => changedPath.startsWith(prefix)))
      nonProductMatches.push({ path: changedPath, surfaces: [], reason: rule.reason })
  }
  for (const rule of policy.pathRules) {
    if (rule.prefixes.some((prefix) => changedPath.startsWith(prefix))) {
      matched.push({ path: changedPath, surfaces: [...rule.surfaces].sort(), reason: rule.reason })
      rule.surfaces.forEach((surface) => selectedIds.add(surface))
    }
  }
}

const classifiedPaths = new Set([...matched, ...nonProductMatches].map((entry) => entry.path))
const fallbackUsed = changedPaths.length === 0 || changedPaths.some((changedPath) => !classifiedPaths.has(changedPath))
if (fallbackUsed) manifest.surfaces.forEach((surface) => selectedIds.add(surface.id))
const surfaceIds = [...selectedIds].sort()
const explanations = fallbackUsed
  ? [{ path: changedPaths.find((changedPath) => !classifiedPaths.has(changedPath)) || '(no changed paths)', surfaces: surfaceIds, reason: 'Unknown path: use the all-surfaces fallback so an unclassified change cannot narrow the suggested tests.' }, ...matched, ...nonProductMatches]
  : [...matched, ...nonProductMatches]

const commandSurfaceCounts = new Map()
for (const surface of manifest.surfaces) {
  for (const command of uniqueCommands(owners(surface)))
    commandSurfaceCounts.set(command, (commandSurfaceCounts.get(command) || 0) + 1)
}
const selectedSurfaces = manifest.surfaces.filter((surface) => selectedIds.has(surface.id))
const selectedCommands = uniqueCommands(selectedSurfaces.flatMap(owners))
const fullCommands = uniqueCommands(manifest.surfaces.flatMap(owners))
const results = options.results ? readJson(options.results, 'results') : null
if (results) validateResults(results)
const failedSelected = results ? new Set(results.selected.failedCommands) : new Set()
const metrics = manifest.surfaces.map((surface) => {
  const commands = uniqueCommands(owners(surface))
  const uniqueCount = commands.filter((command) => commandSurfaceCounts.get(command) === 1).length
  return {
    surfaceId: surface.id,
    selected: selectedIds.has(surface.id),
    ownerCount: commands.length,
    uniqueOwnerCount: uniqueCount,
    uniqueOwnerRatio: commands.length === 0 ? 0 : uniqueCount / commands.length,
    failureYield: results && selectedIds.has(surface.id)
      ? commands.filter((command) => failedSelected.has(command)).length
      : null,
    selectedTimingMs: results && results.selected.surfaceDurationsMs && selectedIds.has(surface.id)
      ? results.selected.surfaceDurationsMs[surface.id] ?? null
      : null,
    fullTimingMs: results && results.full.surfaceDurationsMs
      ? results.full.surfaceDurationsMs[surface.id] ?? null
      : null
  }
}).sort((left, right) => left.surfaceId.localeCompare(right.surfaceId))

const report = {
  contract: 'haxe-rust-affected-test-observation',
  schemaVersion: 1,
  policy: {
    mode: policy.mode,
    selectionEffect: policy.selectionEffect,
    unknownPathFallback: policy.unknownPathFallback,
    productTestRetries: manifest.retryPolicy.productTestRetries,
    networkBootstrapRetries: manifest.retryPolicy.networkBootstrapRetries,
    quarantineRule: manifest.retryPolicy.quarantine,
    currentQuarantines: manifest.retryPolicy.currentQuarantines
  },
  changedPaths,
  selection: {
    fallbackUsed,
    surfaceIds,
    commands: selectedCommands,
    sentinels: policy.alwaysRunSentinels,
    explanations
  },
  comparison: results ? {
    resultData: 'supplied',
    selectedOwnerCount: selectedCommands.length,
    fullOwnerCount: fullCommands.length,
    ownerRatio: selectedCommands.length / fullCommands.length,
    selectedDurationMs: results.selected.durationMs,
    fullDurationMs: results.full.durationMs,
    selectedFailedCommands: [...results.selected.failedCommands].sort(),
    fullFailedCommands: [...results.full.failedCommands].sort(),
    failureYield: results.selected.failedCommands.length
  } : {
    resultData: 'unavailable',
    selectedOwnerCount: selectedCommands.length,
    fullOwnerCount: fullCommands.length,
    ownerRatio: selectedCommands.length / fullCommands.length,
    selectedDurationMs: null,
    fullDurationMs: null,
    selectedFailedCommands: null,
    fullFailedCommands: null,
    failureYield: null
  },
  metrics
}

fs.mkdirSync(path.dirname(options.output), { recursive: true })
fs.writeFileSync(options.output, `${JSON.stringify(report, null, 2)}\n`)
console.log(`[affected-test-observer] wrote report-only observation to ${path.relative(repoRoot, options.output)}`)
