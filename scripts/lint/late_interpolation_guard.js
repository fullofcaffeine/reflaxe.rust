#!/usr/bin/env node
/**
 * Stops `'${expression}'` late in a large compiler file.
 *
 * Why: Haxe 4 parses the expression in a `${...}` from a text as long as the file up to that place, so that error
 * positions are right. In a file of 1.6 MB each one cost about 0.4 billion instructions on every cold compile,
 * also in code that never runs. The 90 in two files were 45% of the whole compile of an example (haxe_rust-xvu2).
 *
 * What: each source file has a budget: the sum of the offsets of its `${`. `'$name'` costs nothing, and neither does
 * joining texts with `+`.
 */
const fs = require('node:fs')
const path = require('node:path')

const BUDGET = 1_000_000
const root = path.resolve(__dirname, '..', '..')

/** The offsets of `${` in single-quoted texts of Haxe source, without comments and double-quoted texts. */
function interpolations(source) {
  const found = []
  let at = 0
  const skipPast = (end) => {
    const index = source.indexOf(end, at)
    at = index < 0 ? source.length : index + end.length
  }
  const skipQuoted = (end) => {
    while (at < source.length && source[at] !== end) at += source[at] === '\\' ? 2 : 1
    at++
  }
  // Reads code up to the `}` that closes a `${`, or to the end. That code can hold braces and texts of its own.
  const readCode = (nested) => {
    let depth = 0
    while (at < source.length) {
      const two = source.slice(at, at + 2)
      const one = source[at]
      at += two === '//' || two === '/*' || two === '~/' ? 2 : 1
      if (two === '//') skipPast('\n')
      else if (two === '/*') skipPast('*/')
      else if (two === '~/') skipQuoted('/')
      else if (one === '"') skipQuoted('"')
      else if (one === "'") readText()
      else if (one === '{') depth++
      else if (one === '}' && depth-- === 0 && nested) return
    }
  }
  const readText = () => {
    while (at < source.length && source[at] !== "'") {
      const two = source.slice(at, at + 2)
      if (two === '${') found.push(at)
      at += two === '${' || two === '$$' || source[at] === '\\' ? 2 : 1
      if (two === '${') readCode(true)
    }
    at++
  }
  readCode(false)
  return found
}

/** The cost of a source file that is over the budget, with the line of its last `${`; null for other files. */
function tooLate(source) {
  const found = interpolations(source)
  const cost = found.reduce((sum, offset) => sum + offset, 0)
  return cost > BUDGET ? { cost, line: source.slice(0, found[found.length - 1]).split('\n').length } : null
}

function check(directory) {
  const problems = []
  for (const name of fs.readdirSync(directory, { recursive: true })) {
    if (!name.endsWith('.hx')) continue
    const late = tooLate(fs.readFileSync(path.join(directory, name), 'utf8'))
    if (late)
      problems.push(`${name}:${late.line}: \${...} makes every compile slower here (cost ${late.cost}, budget ${BUDGET}). Join the texts with + or use a local and '$name'.`)
  }
  return problems
}

module.exports = { interpolations, tooLate }

if (require.main === module) {
  const problems = ['src', 'vendor/reflaxe/src'].flatMap((name) => check(path.join(root, name)).map((problem) => `${name}/${problem}`))
  for (const problem of problems) console.error(`[guard:late-interpolation] ${problem}`)
  if (problems.length > 0) process.exit(1)
  console.log('[guard:late-interpolation] OK')
}
