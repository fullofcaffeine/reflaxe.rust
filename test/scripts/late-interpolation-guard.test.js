#!/usr/bin/env node
const assert = require('node:assert/strict')
const { interpolations, tooLate } = require('../../scripts/lint/late_interpolation_guard.js')

const count = (source) => interpolations(source).length
assert.equal(count("var a = '$name'; var b = '$$' + '$${x}';"), 0)
assert.equal(count("// it's '${a}'\n/* '${b}' */ var c = \"${d}\"; var e = ~/['\"]${f}/g;"), 0)
assert.equal(count("var a = 'x ${b} ${c}';"), 2)
// The code in `${...}` can hold texts, with an apostrophe too.
assert.equal(count("var a = 'x ${f('it\\'s')} z'; var b = '${q}';"), 2)
assert.equal(count("var a = '${c ? 'a' : \"it's\"}'; var b = '${q}'; var d = '${r}';"), 3)
assert.equal(count("var a = '${[for (i in 0...2) { '${i}'; }]}'; var b = '${q}';"), 3)

const padding = ' '.repeat(1_000_001)
assert.equal(tooLate(`var a = '\${b}';${padding}`), null)
assert.equal(tooLate(`\n${padding}var a = '\${b}';`).line, 2)
console.log('[late-interpolation-guard] OK')
