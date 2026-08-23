#!/usr/bin/env node
'use strict'

const assert = require('assert')
const fs = require('fs')
const os = require('os')
const path = require('path')
const { spawnSync } = require('child_process')

const repoRoot = path.resolve(__dirname, '..', '..')
const bundledHaxe = path.join(repoRoot, 'node_modules', '.bin', 'haxe')
const haxe = fs.existsSync(bundledHaxe) ? bundledHaxe : 'haxe'

function compile(root, label, testCase) {
  const caseRoot = path.join(root, label)
  const outputRoot = path.join(caseRoot, 'out')
  fs.mkdirSync(caseRoot, { recursive: true })
  const mainSource = testCase.mainSource || [
      '// Keep metadata on line 2 so the source-position contract is exact.',
      testCase.metadata,
      'class Main { static function main():Void {} }',
      ''
    ].join('\n')
  fs.writeFileSync(path.join(caseRoot, 'Main.hx'), mainSource)
  for (const [filename, source] of Object.entries(testCase.files || {})) {
    fs.writeFileSync(path.join(caseRoot, filename), source)
  }
  return spawnSync(haxe, [
    '-cp', caseRoot,
    '-lib', 'reflaxe.rust',
    '-D', 'rust_codegen_only',
    '-D', `rust_output=${outputRoot}`,
    '-main', 'Main'
  ], { cwd: repoRoot, encoding: 'utf8' })
}

function output(result) {
  return `${result.stdout || ''}${result.stderr || ''}`
}

function expectFailure(root, testCase) {
  const first = compile(root, `${testCase.label}-first`, testCase)
  const second = compile(root, `${testCase.label}-second`, testCase)
  assert.notStrictEqual(first.status, 0, `${testCase.label} unexpectedly compiled`)
  assert.notStrictEqual(second.status, 0, `${testCase.label} unexpectedly compiled on repeat`)

  const firstOutput = output(first).replaceAll(`${testCase.label}-first`, '<case>')
  const secondOutput = output(second).replaceAll(`${testCase.label}-second`, '<case>')
  assert.strictEqual(secondOutput, firstOutput, `${testCase.label} diagnostic must be repeatable`)
  assert.match(firstOutput, new RegExp(`\\[${testCase.id}\\]`), `${testCase.label} must use its stable diagnostic ID`)
  assert.match(firstOutput, testCase.message, `${testCase.label} must explain the rejected grammar`)
  const sourcePattern = testCase.sourcePattern || new RegExp(`Main\\.hx:${testCase.expectedLine || '2'}: characters [0-9]+-[0-9]+`)
  assert.match(firstOutput, sourcePattern, `${testCase.label} must point to the metadata source`)
}

function main() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-cargo-grammar-'))
  try {
    const cases = [
      {
        label: 'extra-parameter',
        metadata: '@:rustCargo({name: "serde", version: "1"}, "ignored = \\"1\\"")',
        id: 'HXRS-METADATA-ARITY',
        message: /`@:rustCargo` requires a single parameter/
      },
      {
        label: 'unknown-field',
        metadata: '@:rustCargo({name: "serde", versoin: "1"})',
        id: 'HXRS-METADATA-VALUE',
        message: /unknown field `versoin`/
      },
      {
        label: 'duplicate-field',
        metadata: '@:rustCargo({name: "serde", version: "1", version: "2"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `version` can only be declared once/
      },
      {
        label: 'missing-source',
        metadata: '@:rustCargo({name: "serde"})',
        id: 'HXRS-METADATA-VALUE',
        message: /requires one of `version`, `path`, or `git`/
      },
      {
        label: 'path-and-git',
        metadata: '@:rustCargo({name: "serde", path: "../serde", git: "https://example.invalid/serde.git"})',
        id: 'HXRS-METADATA-VALUE',
        message: /fields `path` and `git` cannot be combined/
      },
      {
        label: 'selector-without-git',
        metadata: '@:rustCargo({name: "serde", version: "1", branch: "next"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `branch` requires `git`/
      },
      {
        label: 'multiple-git-selectors',
        metadata: '@:rustCargo({name: "serde", git: "https://example.invalid/serde.git", branch: "next", tag: "v1"})',
        id: 'HXRS-METADATA-VALUE',
        message: /only one of `branch`, `tag`, or `rev`/
      },
      {
        label: 'empty-version',
        metadata: '@:rustCargo({name: "serde", version: ""})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `version` must not be empty/
      },
      {
        label: 'empty-feature',
        metadata: '@:rustCargo({name: "serde", version: "1", features: [""]})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `features` must not contain an empty string/
      },
      {
        label: 'control-character-version',
        metadata: '@:rustCargo({name: "serde", version: "1\\n2"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `version` must not contain control characters/
      },
      {
        label: 'control-character-feature',
        metadata: '@:rustCargo({name: "serde", version: "1", features: ["derive\\runsafe"]})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `features` must not contain control characters/
      },
      {
        label: 'control-character-name',
        metadata: '@:rustCargo({name: "serde\\n", version: "1"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `name` must not contain control characters/,
        sourcePattern: /Main\.hx:2: characters 20-29/
      },
      {
        label: 'invalid-name',
        metadata: '@:rustCargo({name: "serde injected", version: "1"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `name` must be a valid Cargo package name/
      },
      ...[
        ['leading-hyphen-name', '-serde'],
        ['trailing-hyphen-name', 'serde-'],
        ['leading-underscore-name', '_serde'],
        ['trailing-underscore-name', 'serde_'],
        ['uppercase-name', 'Serde']
      ].map(([label, name]) => ({
        label,
        metadata: `@:rustCargo({name: "${name}", version: "1"})`,
        id: 'HXRS-METADATA-VALUE',
        message: /field `name` must be a valid Cargo package name/
      })),
      {
        label: 'invalid-package-alias',
        metadata: '@:rustCargo({name: "serde_alias", version: "1", "package": "serde injected"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `package` must be a valid Cargo package name/
      },
      {
        label: 'wrong-name-type',
        metadata: '@:rustCargo({name: true, version: "1"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `name` must be a string/
      },
      {
        label: 'non-object-value',
        metadata: '@:rustCargo(42)',
        id: 'HXRS-METADATA-VALUE',
        message: /must be a compile-time constant string or object/,
        sourcePattern: /Main\.hx:2: characters 13-15/
      },
      {
        label: 'missing-name',
        metadata: '@:rustCargo({version: "1"})',
        id: 'HXRS-METADATA-VALUE',
        message: /must include a non-empty `name` field/,
        sourcePattern: /Main\.hx:2: characters 13-27/
      },
      {
        label: 'wrong-version-type',
        metadata: '@:rustCargo({name: "serde", version: true})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `version` must be a string/
      },
      {
        label: 'wrong-feature-item-type',
        metadata: '@:rustCargo({name: "serde", version: "1", features: ["derive", 1]})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `features` must contain only strings/
      },
      {
        label: 'wrong-features-type',
        metadata: '@:rustCargo({name: "serde", version: "1", features: "derive"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `features` must be an array of strings/
      },
      {
        label: 'wrong-optional-type',
        metadata: '@:rustCargo({name: "serde", version: "1", optional: "yes"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `optional` must be a bool literal/
      },
      {
        label: 'wrong-default-features-type',
        metadata: '@:rustCargo({name: "serde", version: "1", defaultFeatures: "no"})',
        id: 'HXRS-METADATA-VALUE',
        message: /field `defaultFeatures` must be a bool literal/
      },
      ...['path', 'git', 'branch', 'tag', 'rev', 'package'].map((field) => ({
        label: `wrong-${field}-type`,
        metadata: `@:rustCargo({name: "serde", version: "1", ${field === 'package' ? '"package"' : field}: true})`,
        id: 'HXRS-METADATA-VALUE',
        message: new RegExp('field `' + field + '` must be a string')
      })),
      {
        label: 'split-source-conflict',
        metadata: '@:rustCargo({name: "serde", path: "../serde"})\n@:rustCargo({name: "serde", git: "https://example.invalid/serde.git"})',
        id: 'HXRS-METADATA-VALUE',
        message: /fields `path` and `git` cannot be combined/,
        expectedLine: '3'
      },
      {
        label: 'split-bool-conflict',
        metadata: '@:rustCargo({name: "serde", version: "1", optional: false})\n@:rustCargo({name: "serde", version: "1", optional: true})',
        id: 'HXRS-CARGO-DEPENDENCY-CONFLICT',
        message: /Conflicting `@:rustCargo` optional/,
        expectedLine: '3'
      },
      {
        label: 'cross-module-conflict-order',
        mainSource: 'class Main { static function main():Void { new ZDep(); new ADep(); } }\n',
        files: {
          'ZDep.hx': '@:rustCargo({name: "serde", version: "2"})\nclass ZDep { public function new() {} }\n',
          'ADep.hx': '@:rustCargo({name: "serde", version: "1"})\nclass ADep { public function new() {} }\n'
        },
        id: 'HXRS-CARGO-DEPENDENCY-CONFLICT',
        message: /Conflicting `@:rustCargo` version for dependency `serde`: `1` vs `2`/,
        sourcePattern: /ZDep\.hx:1: characters 38-41/
      },
      ...[
        ['normalized-name-collision-forward', 'new HyphenDep(); new UnderscoreDep();'],
        ['normalized-name-collision-reverse', 'new UnderscoreDep(); new HyphenDep();']
      ].map(([label, body]) => ({
        label,
        mainSource: `class Main { static function main():Void { ${body} } }\n`,
        files: {
          'HyphenDep.hx': '@:rustCargo({name: "foo-bar", version: "1"})\nclass HyphenDep { public function new() {} }\n',
          'UnderscoreDep.hx': '@:rustCargo({name: "foo_bar", version: "1"})\nclass UnderscoreDep { public function new() {} }\n'
        },
        id: 'HXRS-CARGO-CRATE-IDENTITY-CONFLICT',
        message: /dependencies `foo-bar` .* `foo_bar` .* same Rust crate identity `foo_bar`/,
        sourcePattern: /UnderscoreDep\.hx:1: characters [0-9]+-[0-9]+/
      }))
    ]

    for (const testCase of cases) expectFailure(root, testCase)
  } finally {
    fs.rmSync(root, { recursive: true, force: true })
  }

  console.log('[rust-cargo-metadata-grammar] OK')
}

main()
