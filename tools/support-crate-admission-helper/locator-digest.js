const assert = require('node:assert/strict')

/**
 * Derive the compiler's closed helper pin from freshly built package bytes.
 * Keep the surrounding locator source intact and reject missing or ambiguous
 * declarations, so a source-layout change cannot silently skip generation.
 */
function withHelperDigest(locator, digest) {
  assert.match(digest, /^[0-9a-f]{64}$/, 'helper digest must contain 64 lowercase hexadecimal characters')
  const declaration = /^(\s*static inline var DARWIN_ARM64_SHA256:String = ")[0-9a-f]{64}(";[^\n]*)$/gm
  assert.equal([...locator.matchAll(declaration)].length, 1, 'helper locator must contain exactly one digest declaration')
  return locator.replace(declaration, (_match, prefix, suffix) => `${prefix}${digest}${suffix}`)
}

module.exports = { withHelperDigest }
