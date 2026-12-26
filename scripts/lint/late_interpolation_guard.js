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
  const tokens = /\/\*[\s\S]*?\*\/|\/\/[^\n]*|~\/(?:\\.|[^\/\\\n])+\/|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'/g
  const found = []
  for (const token of source.matchAll(tokens))
    if (token[0].startsWith("'"))
      for (const part of token[0].matchAll(/\$\$|\$\{/g))
        if (part[0] === '${') found.push(token.index + part.index)
  return found
}

function check(directory) {
  const problems = []
  for (const name of fs.readdirSync(directory, { recursive: true })) {
    if (!name.endsWith('.hx')) continue
    const source = fs.readFileSync(path.join(directory, name), 'utf8')
    const found = interpolations(source)
    const cost = found.reduce((sum, offset) => sum + offset, 0)
    if (cost > BUDGET) {
      const line = source.slice(0, found[found.length - 1]).split('\n').length
      problems.push(`${name}:${line}: \${...} makes every compile slower here (cost ${cost}, budget ${BUDGET}). Join the texts with + or use a local and '$name'.`)
    }
  }
  return problems
}

module.exports = { check, interpolations }

if (require.main === module) {
  const problems = ['src', 'vendor/reflaxe/src'].flatMap((name) => check(path.join(root, name)).map((problem) => `${name}/${problem}`))
  for (const problem of problems) console.error(`[guard:late-interpolation] ${problem}`)
  if (problems.length > 0) process.exit(1)
  console.log('[guard:late-interpolation] OK')
}
