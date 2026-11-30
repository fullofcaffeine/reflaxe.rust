'use strict'

// Contract for scripts/ci/check-declared-rust-modules.js: every generated module file must be declared
// by a `mod` item, and every file-backed `mod` item must have a file. Cargo itself ignores undeclared
// files, which is how empty stub modules for dead-code-eliminated classes went unnoticed.

const assert = require('node:assert')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { checkCrate, declaredModulePaths } = require('../../scripts/ci/check-declared-rust-modules')

function crate(files) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hxrs-declared-modules-'))
  fs.writeFileSync(path.join(dir, 'Cargo.toml'), '[package]\nname = "fixture"\n')
  for (const [relative, text] of Object.entries(files)) {
    const file = path.join(dir, 'src', relative)
    fs.mkdirSync(path.dirname(file), { recursive: true })
    fs.writeFileSync(file, text)
  }
  return dir
}

function problems(files) {
  const dir = crate(files)
  try {
    return checkCrate(dir).map((problem) => problem.slice(dir.length + 2))
  } finally {
    fs.rmSync(dir, { recursive: true, force: true })
  }
}

// Flat layout: declared files pass.
assert.deepStrictEqual(problems({ 'main.rs': 'mod a;\npub mod b;\nfn main() {}\n', 'a.rs': '', 'b.rs': '' }), [])

// An emitted file without a `mod` item is reported (the stub-module regression).
assert.deepStrictEqual(problems({ 'main.rs': 'mod a;\nfn main() {}\n', 'a.rs': '', 'stub.rs': 'pub struct Stub {}\n' }), [
  "src/stub.rs is not declared by any 'mod' item"
])

// A `mod` item without a file is reported.
assert.deepStrictEqual(problems({ 'main.rs': 'mod missing;\nfn main() {}\n' }), [
  "src/main.rs declares 'mod missing;' but no module file exists"
])

// Nested output: inline parent blocks in main.rs and file-backed parents both resolve.
assert.deepStrictEqual(problems({
  'main.rs': 'pub mod demo {\n    pub mod domain;\n}\npub mod sys;\nfn main() {}\n',
  'demo/domain.rs': 'pub mod widget;\n',
  'demo/domain/widget.rs': '',
  'sys.rs': 'pub mod io;\n',
  'sys/io/mod.rs': ''
}), [])

// Braces and `mod` spellings inside strings, character literals, and comments do not count.
assert.deepStrictEqual(
  declaredModulePaths('mod a;\nfn f() { let s = "}{ mod fake;"; let c = \'}\'; let r = r#"mod raw;"#; }\n// mod commented;\n/* mod block; */\nmod b { mod c; }\n'),
  [['a'], ['b', 'c']]
)

// Raw byte strings, nested block comments, and non-ASCII character literals are skipped correctly.
assert.deepStrictEqual(
  declaredModulePaths('mod a;\nfn f() { let b = br#"}"#; let e = \'\u{1F600}\'; let p = \'😀\'; let q = \'}\'; }\n/* outer /* inner } */ mod hidden; */\nmod z;\n'),
  [['a'], ['z']]
)

console.log('[declared-rust-modules-test] OK')
