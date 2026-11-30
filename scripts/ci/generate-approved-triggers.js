#!/usr/bin/env node
'use strict'

// Why: workflow trigger settings must not drift from their reviewed write-job policy.
// What: the existing writeJobs triggerConfig owns each approved trigger value.
// How: regenerate only the workflow's `on` mapping, retaining other trigger values
// and every byte outside that mapping. Validate all plans before writing any file.
const fs = require('node:fs')
const path = require('node:path')
const YAML = require('yaml')

function parse(source, label) {
  const document = YAML.parseDocument(source, { uniqueKeys: true, merge: false })
  if (document.errors.length) throw new Error(`${label}: ${document.errors.map(error => error.message).join('; ')}`)
  const value = document.toJS({ maxAliasCount: 0 })
  return { document, value }
}
function stable(value) {
  if (Array.isArray(value)) return value.map(stable)
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]))
  return value
}
function generate(root, check) {
  const policy = parse(fs.readFileSync(path.join(root, '.github/ci-supply-chain-policy.json'), 'utf8'), 'policy').value
  if (!policy.writeJobs || typeof policy.writeJobs !== 'object' || Array.isArray(policy.writeJobs)) throw new Error('policy requires writeJobs')
  const workflows = new Map()
  for (const [key, approval] of Object.entries(policy.writeJobs)) {
    const match = /^(\.github\/workflows\/[^/]+\.ya?ml)#[^#]+$/.exec(key)
    if (!match || !approval || typeof approval.trigger !== 'string' || !Object.hasOwn(approval, 'triggerConfig')) throw new Error(`invalid trigger approval: ${key}`)
    const relative = match[1]
    if (!workflows.has(relative)) workflows.set(relative, new Map())
    const triggers = workflows.get(relative)
    if (triggers.has(approval.trigger) && JSON.stringify(stable(triggers.get(approval.trigger))) !== JSON.stringify(stable(approval.triggerConfig))) {
      throw new Error(`conflicting approvals for ${relative} trigger ${approval.trigger}`)
    }
    triggers.set(approval.trigger, approval.triggerConfig)
  }
  const plans = []
  for (const [relative, triggers] of workflows) {
    const file = path.join(root, relative)
    const source = fs.readFileSync(file, 'utf8')
    const { document, value } = parse(source, relative)
    const pair = document.contents?.items?.find(item => item.key?.value === 'on')
    if (!pair || !YAML.isMap(pair.value) || !value.on || Array.isArray(value.on)) throw new Error(`${relative}: on must be a mapping`)
    // Source ranges preserve surrounding bytes only for the repository's root layout.
    // Refuse other valid YAML forms rather than silently moving a trigger out of on.
    const lineStart = source.lastIndexOf('\n', pair.key.range[0] - 1) + 1
    if (!YAML.isMap(document.contents) || document.contents.flow || pair.key.range[0] !== lineStart) {
      throw new Error(`${relative}: workflow root must be an unindented block mapping`)
    }
    for (const [trigger, config] of triggers) value.on[trigger] = config
    const mapping = YAML.stringify(value.on).trimEnd().split('\n').map(line => `  ${line}`).join('\n')
    const generated = source.slice(0, pair.key.range[0]) + `on:\n${mapping}\n` + source.slice(pair.value.range[2])
    plans.push({ file, relative, source, generated })
  }
  if (check) {
    const stale = plans.filter(plan => plan.source !== plan.generated)
    if (stale.length) throw new Error(`generated trigger configuration is stale: ${stale.map(plan => plan.relative).join(', ')}; run npm run ci:sync-triggers`)
  } else {
    for (const plan of plans) if (plan.source !== plan.generated) fs.writeFileSync(plan.file, plan.generated)
  }
}
try {
  let root = process.cwd()
  let check = false
  const args = process.argv.slice(2)
  for (let index = 0; index < args.length; index++) {
    if (args[index] === '--check') check = true
    else if (args[index] === '--root' && args[index + 1]) root = path.resolve(args[++index])
    else throw new Error(`unknown argument: ${args[index]}`)
  }
  generate(root, check)
  console.log(`[ci:triggers] ${check ? 'OK' : 'Generated approved trigger configuration'}`)
} catch (error) {
  console.error(`[ci:triggers] ${error.message}`)
  process.exitCode = 1
}
