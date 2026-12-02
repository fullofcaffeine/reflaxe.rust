#!/usr/bin/env node
'use strict'

/**
 * Why: Cargo silently ignores a `.rs` file under `src/` that no `mod` item declares. The compiler once
 * wrote empty stub modules for classes that Haxe's dead-code elimination had removed, while the crate
 * root never declared them; the crate still built until a helper referenced one of them. A build alone
 * therefore cannot catch a disagreement between "files emitted" and "modules declared".
 *
 * What: for a generated crate, every `src/**\/*.rs` file except the crate root must be declared by a
 * `mod <name>;` item in its parent module file, and every file-backed `mod <name>;` item must point to
 * an existing file. Inline modules (`mod x { ... }`) need no file.
 *
 * How: a `mod name;` item in `src/main.rs` (or `src/lib.rs`) declares `src/name.rs`; in `src/a.rs` or
 * `src/a/mod.rs` it declares `src/a/name.rs`; inside an inline `mod outer { ... }` block it declares the
 * file one directory deeper (`outer/name.rs`), as rustc resolves it. A `name/mod.rs` file also counts.
 * Usage: node scripts/ci/check-declared-rust-modules.js <crate-dir>...
 */

const fs = require('node:fs')
const path = require('node:path')

/**
 * Returns every file-backed `mod name;` item in `text` as its module path relative to the file's own
 * module directory: `mod a;` gives ['a'], and `mod a;` inside an inline `mod outer { ... }` gives
 * ['outer', 'a']. Strings, character literals, and comments are skipped so braces inside them do not
 * change the nesting depth.
 */
function declaredModulePaths(text) {
  const out = []
  const stack = []
  let depth = 0
  let i = 0
  const n = text.length
  while (i < n) {
    const c = text[i]
    if (c === '/' && text[i + 1] === '/') {
      const e = text.indexOf('\n', i)
      i = e < 0 ? n : e
      continue
    }
    if (c === '/' && text[i + 1] === '*') {
      // Rust block comments nest.
      let nesting = 1
      i += 2
      while (i < n && nesting > 0) {
        if (text[i] === '/' && text[i + 1] === '*') {
          nesting++
          i += 2
        } else if (text[i] === '*' && text[i + 1] === '/') {
          nesting--
          i += 2
        } else {
          i++
        }
      }
      continue
    }
    // Raw strings `r"..."`, `r#"..."#`, and raw byte strings `br"..."`.
    const rawStart = c === 'b' && text[i + 1] === 'r' ? i + 1 : (c === 'r' ? i : -1)
    const raw = rawStart >= 0 ? /^r(#*)"/.exec(text.slice(rawStart, rawStart + 64)) : null
    if (raw && (i === 0 || !/[A-Za-z0-9_]/.test(text[i - 1]))) {
      i = rawStart
      const terminator = '"' + raw[1]
      const e = text.indexOf(terminator, i + raw[0].length)
      i = e < 0 ? n : e + terminator.length
      continue
    }
    if (c === '"') {
      i++
      while (i < n && text[i] !== '"') i += text[i] === '\\' ? 2 : 1
      i++
      continue
    }
    if (c === "'") {
      const ch = /^'(?:\\(?:x[0-9A-Fa-f]{2}|u\{[0-9A-Fa-f]+\}|.)|[^\\'\n])'/u.exec(text.slice(i, i + 16))
      i += ch ? ch[0].length : 1
      continue
    }
    if (c === '{') {
      depth++
      i++
      continue
    }
    if (c === '}') {
      depth--
      while (stack.length > 0 && stack[stack.length - 1].depth > depth) stack.pop()
      i++
      continue
    }
    if (c === 'm' && (i === 0 || !/[A-Za-z0-9_]/.test(text[i - 1]))) {
      const item = /^mod\s+(?:r#)?([A-Za-z_][A-Za-z0-9_]*)\s*([;{])/.exec(text.slice(i, i + 256))
      if (item) {
        if (item[2] === ';') {
          out.push([...stack.map((entry) => entry.name), item[1]])
        } else {
          depth++
          stack.push({ name: item[1], depth })
        }
        i += item[0].length
        continue
      }
    }
    i++
  }
  return out
}

function listRustFiles(dir) {
  const out = []
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name)
    if (entry.isDirectory()) out.push(...listRustFiles(full))
    else if (entry.isFile() && entry.name.endsWith('.rs')) out.push(full)
  }
  return out
}

function checkCrate(crateDir) {
  const problems = []
  const src = path.join(crateDir, 'src')
  if (!fs.existsSync(src)) return [`${crateDir}: missing src/ directory`]
  const root = ['main.rs', 'lib.rs'].map((name) => path.join(src, name)).find((file) => fs.existsSync(file))
  if (root == null) return [`${crateDir}: missing src/main.rs or src/lib.rs`]

  const files = listRustFiles(src)
  const declared = new Set()
  for (const file of files) {
    const relative = path.relative(src, file)
    const base = path.basename(relative, '.rs')
    // Directory that holds this module's file-backed children.
    const ownDir = file === root ? src : (base === 'mod' ? path.dirname(file) : path.join(path.dirname(file), base))
    for (const segments of declaredModulePaths(fs.readFileSync(file, 'utf8'))) {
      const dir = path.join(ownDir, ...segments.slice(0, -1))
      const name = segments[segments.length - 1]
      const candidates = [path.join(dir, `${name}.rs`), path.join(dir, name, 'mod.rs')]
      const found = candidates.find((candidate) => fs.existsSync(candidate))
      if (found) declared.add(found)
      else problems.push(`${crateDir}: src/${relative} declares 'mod ${segments.join('::')};' but no module file exists`)
    }
  }
  for (const file of files) {
    if (file !== root && !declared.has(file)) {
      problems.push(`${crateDir}: src/${path.relative(src, file)} is not declared by any 'mod' item`)
    }
  }
  return problems
}

if (require.main === module) {
  const crates = process.argv.slice(2)
  if (crates.length === 0) {
    console.error('usage: check-declared-rust-modules.js <crate-dir>...')
    process.exit(2)
  }
  const problems = crates.flatMap(checkCrate)
  if (problems.length > 0) {
    for (const problem of problems) console.error(`[declared-rust-modules] ${problem}`)
    process.exit(1)
  }
}

module.exports = { checkCrate, declaredModulePaths }
