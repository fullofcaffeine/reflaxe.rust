#!/usr/bin/env node

const assert = require('node:assert/strict')
const crypto = require('node:crypto')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const net = require('node:net')
const { spawn, spawnSync } = require('node:child_process')
const test = require('node:test')

const repoRoot = path.resolve(__dirname, '..', '..')
const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'contained_unsafe_boundary_red_state')
const copiedOutput = path.join(fixtureRoot, 'out_test_copied')
const ambientOutput = path.join(fixtureRoot, 'out_test_ambient')
const defaultHaxe = path.join(
  repoRoot,
  'node_modules',
  '.bin',
  process.platform === 'win32' ? 'haxe.cmd' : 'haxe'
)
const haxe = process.env.HAXE_BIN || defaultHaxe
const haxeServer = process.env.HAXE_SERVER_BIN || haxe
const cargo = process.env.CARGO_BIN || 'cargo'

function compile(hxml, outputName) {
  return spawnSync(haxe, [hxml, '-D', `rust_output=${outputName}`], {
    cwd: fixtureRoot,
    encoding: 'utf8',
    env: process.env
  })
}

function transcript(result) {
  return `${result.stdout || ''}${result.stderr || ''}`
}

function snapshotTree(root, normalizeGeneratedManifest = false) {
  const entries = []
  const visit = (absolute, relative) => {
    const stat = fs.lstatSync(absolute)
    const identity = { path: relative, mode: stat.mode }
    if (stat.isDirectory()) {
      entries.push({ ...identity, kind: 'directory' })
      for (const name of fs.readdirSync(absolute).sort()) {
        visit(path.join(absolute, name), relative === '' ? name : `${relative}/${name}`)
      }
    } else if (stat.isFile()) {
      let bytes = fs.readFileSync(absolute)
      if (normalizeGeneratedManifest && relative === '_GeneratedFiles.json') {
        const manifest = JSON.parse(bytes.toString('utf8'))
        assert.equal(Object.hasOwn(manifest, 'id'), true)
        assert.equal(Object.hasOwn(manifest, 'wasCached'), true)
        // Reflaxe assigns these two request-specific fields. All other generated-manifest fields,
        // every path and mode, and every regular-file size and digest remain exact observers.
        delete manifest.id
        delete manifest.wasCached
        bytes = Buffer.from(JSON.stringify(manifest))
      }
      const sha256 = crypto.createHash('sha256').update(bytes).digest('hex')
      entries.push({ ...identity, size: bytes.length, kind: 'file', sha256 })
    } else if (stat.isSymbolicLink()) {
      entries.push({ ...identity, kind: 'symlink', target: fs.readlinkSync(absolute) })
    } else {
      entries.push({ ...identity, kind: 'other' })
    }
  }
  visit(root, '')
  return entries
}

async function unusedLoopbackPort() {
  const server = net.createServer()
  await new Promise((resolve, reject) => {
    server.once('error', reject)
    server.listen(0, '127.0.0.1', resolve)
  })
  const address = server.address()
  assert.notEqual(address, null)
  const port = address.port
  await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()))
  return port
}

async function waitForCompilerServer(port, compilerProcess) {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    const probe = spawnSync(haxe, ['--connect', String(port), '-version'], {
      cwd: repoRoot,
      encoding: 'utf8',
      env: process.env
    })
    if (probe.status === 0) return
    if (compilerProcess.exitCode !== null) {
      throw new Error(`Haxe compiler server exited early with status ${compilerProcess.exitCode}`)
    }
    await new Promise(resolve => setTimeout(resolve, 25))
  }
  throw new Error('Haxe compiler server did not become ready')
}

function compileThroughServer(port, fixtureRoot, reserved) {
  const args = ['--connect', String(port), 'compile.hxml']
  if (reserved) args.push('-D', 'support_crate_reserved')
  return spawnSync(haxe, args, {
    cwd: fixtureRoot,
    encoding: 'utf8',
    env: process.env
  })
}

function compileAdmittedSourceThroughServer(port, callerRoot, sourceRoot, shadowRoot, extraArgs = []) {
  return spawnSync(haxe, [
    '--connect', String(port),
    '-cp', shadowRoot,
    '-cp', sourceRoot,
    '-lib', 'reflaxe.rust',
    '-D', 'reflaxe_rust_profile=metal',
    '-D', 'rust_no_hxrt',
    '-D', 'rust_no_build',
    '-D', `rust_output=${path.join(callerRoot, 'out')}`,
    ...extraArgs,
    '-main', 'supportcrateadmitted.Main'
  ], {
    cwd: callerRoot,
    encoding: 'utf8',
    env: process.env
  })
}

function compileNegativeFixture(fixture) {
  return spawnSync(haxe, ['compile.hxml'], {
    cwd: path.join(repoRoot, 'test', 'negative', fixture),
    encoding: 'utf8',
    env: process.env
  })
}

function compilePositiveFixture(fixture) {
  return spawnSync(haxe, ['compile.hxml'], {
    cwd: path.join(repoRoot, 'test', 'positive', fixture),
    encoding: 'utf8',
    env: process.env
  })
}

function compileSupportCrateSource(source, extraArgs = []) {
  return compileSupportProject({ files: { 'Main.hx': source }, extraArgs })
}

// A fixture outside the checkout has no `.haxerc`, so the lix `haxe` shim would resolve `-lib
// reflaxe.rust` from the machine's global scope. That only works where a developer registered the
// library globally (CI has no such registration). Give the fixture the repository's own scope: its
// `.haxerc` plus the two library files, with `${SCOPE_DIR}` pointing at this checkout.
function writeRepositoryHaxeScope(dir) {
  fs.copyFileSync(path.join(repoRoot, '.haxerc'), path.join(dir, '.haxerc'))
  fs.mkdirSync(path.join(dir, 'haxe_libraries'), { recursive: true })
  for (const library of fs.readdirSync(path.join(repoRoot, 'haxe_libraries')).filter((name) => name.endsWith('.hxml'))) {
    const text = fs.readFileSync(path.join(repoRoot, 'haxe_libraries', library), 'utf8')
    fs.writeFileSync(path.join(dir, 'haxe_libraries', library), text.split('${SCOPE_DIR}').join(repoRoot))
  }
}

function compileSupportProject({ files, extraArgs = [], main = 'Main', noBuild = true }) {
  const fixtureRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-support-crate-plan-'))
  writeRepositoryHaxeScope(fixtureRoot)
  const output = path.join(fixtureRoot, 'out')
  for (const [relativePath, content] of Object.entries(files)) {
    const absolutePath = path.join(fixtureRoot, relativePath)
    fs.mkdirSync(path.dirname(absolutePath), { recursive: true })
    fs.writeFileSync(absolutePath, content)
  }
  const result = spawnSync(haxe, [
    '-cp', fixtureRoot,
    '-lib', 'reflaxe.rust',
    '-D', 'reflaxe_rust_profile=metal',
    ...(noBuild ? ['-D', 'rust_no_build'] : []),
    '-D', `rust_output=${output}`,
    ...extraArgs,
    '-main', main
  ], {
    cwd: fixtureRoot,
    encoding: 'utf8',
    env: process.env
  })
  result.outputExists = fs.existsSync(output)
  fs.rmSync(fixtureRoot, { recursive: true, force: true })
  return result
}

function supportCrateSource(overrides = '') {
  return `
@:rustSupportCrate({
  name: "native_page_size_support",
  sourceRoot: "native/native_page_size_support",
  unsafePolicy: "audited",
  targets: ["*"],
  dependencies: []${overrides}
})
@:native("native_page_size_support::PageSize")
extern class PageSize {
  public static function current():Int;
}

class Main {
  static function main():Void {
    PageSize.current();
  }
}
`
}

function admittedSourceManifest() {
  return `[package]
name = "sample_support"
version = "0.0.0"
edition = "2021"
publish = false

autobins = false
autoexamples = false
autotests = false
autobenches = false

[lib]
path = "src/lib.rs"

[dependencies]
`
}

function cargoMetadata(manifest) {
  const result = spawnSync(cargo, [
    'metadata', '--no-deps', '--format-version=1', '--manifest-path', manifest
  ], {
    cwd: repoRoot,
    encoding: 'utf8',
    env: process.env
  })
  assert.ifError(result.error)
  assert.equal(result.status, 0, transcript(result))
  return JSON.parse(result.stdout)
}

function compileAdmittedSourceFixture(mutate) {
  const cacheRoot = path.join(repoRoot, '.cache')
  fs.mkdirSync(cacheRoot, { recursive: true })
  const fixtureRoot = fs.mkdtempSync(path.join(cacheRoot, 'support-crate-admission-'))
  const crateRoot = path.join(fixtureRoot, 'native', 'sample_support')
  const output = path.join(fixtureRoot, 'out')
  fs.mkdirSync(path.join(crateRoot, 'src'), { recursive: true })
  fs.writeFileSync(path.join(fixtureRoot, 'Main.hx'), `
@:rustSupportCrate({
  name: "sample_support",
  sourceRoot: "native/sample_support",
  unsafePolicy: "forbid",
  targets: ["*"],
  dependencies: []
})
@:native("sample_support::Api")
extern class SampleSupportApi {
  public static function answer():Int;
}
class Main { static function main():Void { SampleSupportApi.answer(); } }
`)
  fs.writeFileSync(path.join(crateRoot, 'Cargo.toml'), admittedSourceManifest())
  fs.writeFileSync(path.join(crateRoot, 'src', 'lib.rs'), 'pub fn answer() -> i32 { 42 }\n')
  mutate(crateRoot, fixtureRoot)
  const result = spawnSync(haxe, [
    '-lib', 'reflaxe.rust',
    '-D', 'reflaxe_rust_profile=metal',
    '-D', 'rust_no_build',
    '-D', `rust_output=${output}`,
    '-main', 'Main'
  ], {
    cwd: fixtureRoot,
    encoding: 'utf8',
    env: process.env
  })
  result.outputExists = fs.existsSync(output)
  fs.rmSync(fixtureRoot, { recursive: true, force: true })
  return result
}

test('current facilities cannot own a separate contained-unsafe support crate', () => {
  fs.rmSync(copiedOutput, { recursive: true, force: true })
  fs.rmSync(ambientOutput, { recursive: true, force: true })

  try {
    const copied = compile('compile.hxml', 'out_test_copied')
    assert.ifError(copied.error)
    assert.notEqual(copied.status, 0, 'copied unsafe source must fail')
    assert.match(transcript(copied), /usage of an `unsafe` block/)
    assert.match(transcript(copied), /HXRS-CARGO-INVOCATION/)

    const copiedMain = fs.readFileSync(path.join(copiedOutput, 'src', 'main.rs'), 'utf8')
    const copiedHelper = fs.readFileSync(path.join(copiedOutput, 'src', 'unsafe_probe.rs'), 'utf8')
    assert.match(copiedMain, /#!\[forbid\(unsafe_code\)\]/)
    assert.match(copiedHelper, /unsafe \{ std::ptr::read_volatile\(&value\) \}/)

    const ambient = compile('compile.ambient-path.hxml', 'out_test_ambient')
    assert.ifError(ambient.error)
    assert.equal(ambient.status, 0, transcript(ambient))

    const ambientManifest = fs.readFileSync(path.join(ambientOutput, 'Cargo.toml'), 'utf8')
    const ambientMain = fs.readFileSync(path.join(ambientOutput, 'src', 'main.rs'), 'utf8')
    assert.match(ambientManifest,
      /unsafe_support = \{ package = "unsafe_support", path = "\.\.\/support" \}/)
    assert.match(ambientMain, /#!\[forbid\(unsafe_code\)\]/)
    assert.equal(fs.existsSync(path.join(ambientOutput, 'src', 'unsafe_probe.rs')), false)
    assert.equal(fs.existsSync(path.join(ambientOutput, 'support-crates')), false)
  } finally {
    fs.rmSync(copiedOutput, { recursive: true, force: true })
    fs.rmSync(ambientOutput, { recursive: true, force: true })
  }
})

test('a valid support-crate declaration reaches only the unavailable source-admission boundary', () => {
  const result = compileSupportCrateSource(supportCrateSource())
  assert.ifError(result.error)
  assert.notEqual(result.status, 0, 'source admission is not implemented in Stage 2A')
  assert.match(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
  assert.equal(result.outputExists, false, 'Stage 2A must fail before it creates generated output')
})

test('support metadata rejects the ambient post-generation Cargo build path', () => {
  const result = compileSupportProject({
    files: { 'Main.hx': supportCrateSource() },
    noBuild: false
  })
  assert.ifError(result.error)
  assert.notEqual(result.status, 0, 'support metadata unexpectedly allowed the ambient Cargo build path')
  assert.match(transcript(result), /\[HXRS-SUPPORT-CRATE-EXECUTION-CLOSURE\].*rust_no_build/)
  assert.doesNotMatch(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
  assert.equal(result.outputExists, false, 'the rejected Cargo execution mode changed public output')
})

test('support-crate metadata uses a closed compile-time grammar', () => {
  const cases = [
    {
      name: 'missing required field',
      source: supportCrateSource().replace('  dependencies: []\n', ''),
      expected: /\[HXRS-METADATA-VALUE\].*missing required field `dependencies`/
    },
    {
      name: 'unknown field',
      source: supportCrateSource(',\n  command: "cargo build"'),
      expected: /\[HXRS-METADATA-VALUE\].*unknown field `command`/
    },
    {
      name: 'duplicate field',
      source: supportCrateSource(',\n  name: "other_support"'),
      expected: /\[HXRS-METADATA-VALUE\].*duplicate field `name`/
    },
    {
      name: 'parent traversal',
      source: supportCrateSource().replace('native/native_page_size_support', '../native_page_size_support'),
      expected: /\[HXRS-METADATA-VALUE\].*sourceRoot/
    },
    {
      name: 'source root above 32 components',
      source: supportCrateSource().replace(
        'native/native_page_size_support',
        Array.from({ length: 33 }, (_, index) => `d${index}`).join('/')
      ),
      expected: /\[HXRS-METADATA-VALUE\].*sourceRoot/
    },
    {
      name: 'source root component above 255 UTF-8 bytes',
      source: supportCrateSource().replace('native/native_page_size_support', `native/${'é'.repeat(128)}`),
      expected: /\[HXRS-METADATA-VALUE\].*sourceRoot/
    },
    {
      name: 'reserved Rust crate identifier',
      source: supportCrateSource()
        .replaceAll('native_page_size_support', 'crate'),
      expected: /\[HXRS-METADATA-VALUE\].*lowercase Rust identifier/
    },
    ...['std', 'core', 'alloc'].map(name => ({
      name: `backend-reserved crate root ${name}`,
      source: supportCrateSource().replaceAll('native_page_size_support', name),
      expected: /\[HXRS-METADATA-VALUE\].*lowercase Rust identifier/
    })),
    {
      name: 'Cargo-reserved package name test',
      source: supportCrateSource().replaceAll('native_page_size_support', 'test'),
      expected: /\[HXRS-METADATA-VALUE\].*lowercase Rust identifier/
    },
    {
      name: 'crate name longer than Cargo permits',
      source: supportCrateSource().replaceAll('native_page_size_support', `x${'a'.repeat(64)}`),
      expected: /\[HXRS-METADATA-VALUE\].*lowercase Rust identifier/
    },
    ...['_native_page_size_support', 'native_page_size_support_'].map(name => ({
      name: `support package outside shared Cargo grammar ${name}`,
      source: supportCrateSource().replaceAll('native_page_size_support', name),
      expected: /\[HXRS-METADATA-VALUE\].*Cargo package name.*lowercase Rust identifier/
    })),
    {
      name: 'crate path mismatch',
      source: supportCrateSource().replace('native_page_size_support::PageSize', 'other_crate::PageSize'),
      expected: /\[HXRS-METADATA-VALUE\].*`@:native`.*native_page_size_support/
    },
    {
      name: 'invalid unsafe policy',
      source: supportCrateSource().replace('unsafePolicy: "audited"', 'unsafePolicy: "allow"'),
      expected: /\[HXRS-METADATA-VALUE\].*unsafePolicy.*forbid.*audited/
    },
    {
      name: 'target-specific declaration without rust_target',
      source: supportCrateSource().replace('targets: ["*"]', 'targets: ["aarch64-apple-darwin"]'),
      expected: /\[HXRS-METADATA-VALUE\].*requires `-D rust_target=/
    },
    {
      name: 'version range',
      source: supportCrateSource().replace('dependencies: []', 'dependencies: [{name: "libc", version: "^0.2", defaultFeatures: false, features: []}]'),
      expected: /\[HXRS-METADATA-VALUE\].*exact registry version/
    },
    {
      name: 'non-canonical exact version',
      source: supportCrateSource().replace('dependencies: []', 'dependencies: [{name: "libc", version: "=01.2.3", defaultFeatures: false, features: []}]'),
      expected: /\[HXRS-METADATA-VALUE\].*exact registry version/
    },
    {
      name: 'exact version component larger than Cargo SemVer permits',
      source: supportCrateSource().replace('dependencies: []', 'dependencies: [{name: "libc", version: "=18446744073709551616.0.0", defaultFeatures: false, features: []}]'),
      expected: /\[HXRS-METADATA-VALUE\].*exact registry version/
    },
    {
      name: 'self dependency',
      source: supportCrateSource().replace('dependencies: []', 'dependencies: [{name: "native_page_size_support", version: "=1.0.0", defaultFeatures: false, features: []}]'),
      expected: /\[HXRS-METADATA-VALUE\].*cannot depend on itself/
    }
  ]

  for (const fixture of cases) {
    const result = compileSupportCrateSource(fixture.source)
    assert.ifError(result.error)
    assert.notEqual(result.status, 0, `${fixture.name} unexpectedly compiled`)
    assert.match(transcript(result), fixture.expected, fixture.name)
  }
})

test('normalization makes equivalent repeated declarations equal', () => {
  const declaration = supportCrateSource().replace(/\nclass Main[\s\S]*$/, '')
  const first = declaration
    .replace('targets: ["*"]', 'targets: ["x86_64-apple-darwin", "aarch64-apple-darwin"]')
    .replace('dependencies: []', 'dependencies: [{name: "serde", version: "=1.0.0", defaultFeatures: false, features: []}, {name: "libc", version: "=0.2.180", defaultFeatures: false, features: ["std", "alloc"]}]')
  const second = declaration
    .replace('extern class PageSize', 'extern class PageSizeAgain')
    .replace('::PageSize")', '::PageSizeAgain")')
    .replace('targets: ["*"]', 'targets: ["aarch64-apple-darwin", "x86_64-apple-darwin"]')
    .replace('dependencies: []', 'dependencies: [{name: "libc", version: "=0.2.180", defaultFeatures: false, features: ["alloc", "std"]}, {name: "serde", version: "=1.0.0", defaultFeatures: false, features: []}]')
  const source = `${first}\n${second}\nclass Main { static function main():Void {} }\n`
  const result = compileSupportCrateSource(source, ['-D', 'rust_target=x86_64-apple-darwin'])
  assert.ifError(result.error)
  assert.notEqual(result.status, 0, 'source admission is not implemented in Stage 2A')
  assert.match(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
})

test('a valid two-part Cargo target name is preserved exactly', () => {
  const source = supportCrateSource().replace('targets: ["*"]', 'targets: ["wasm32-wasip1"]')
  const result = compileSupportCrateSource(source, ['-D', 'rust_target=wasm32-wasip1'])
  assert.ifError(result.error)
  assert.notEqual(result.status, 0, 'source admission is not implemented in Stage 2A')
  assert.match(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
})

test('a valid Cargo target name can contain a dotted architecture segment', () => {
  const target = 'thumbv8m.main-none-eabi'
  const source = supportCrateSource().replace('targets: ["*"]', `targets: ["${target}"]`)
  const result = compileSupportCrateSource(source, ['-D', `rust_target=${target}`])
  assert.ifError(result.error)
  assert.notEqual(result.status, 0, 'source admission is not implemented in Stage 2A')
  assert.match(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
})

test('the Stage 2A planner cannot read the filesystem', () => {
  const source = fs.readFileSync(path.join(repoRoot, 'src', 'reflaxe', 'rust', 'SupportCrateRequestPlanner.hx'), 'utf8')
  assert.doesNotMatch(source, /sys\.FileSystem|sys\.io\.File|Context\.resolvePath|Context\.getClassPath/)
})

test('support-crate metadata inside an inline record field is rejected', () => {
  const result = compileNegativeFixture('support_crate_reserved_inline_record_field_metadata')
  assert.ifError(result.error)
  assert.notEqual(result.status, 0, 'inline record field metadata unexpectedly compiled')
  assert.match(transcript(result), /\[HXRS-METADATA-PLACEMENT\].*only on an extern class/)
})

test('support-crate metadata on type parameters and function arguments is rejected', () => {
  for (const fixture of [
    'support_crate_reserved_type_parameter_metadata',
    'support_crate_reserved_recursive_type_parameter_metadata',
    'support_crate_reserved_local_type_parameter_metadata',
    'support_crate_reserved_local_record_type_metadata',
    'support_crate_reserved_expression_record_type_metadata',
    'support_crate_reserved_class_init_metadata',
    'support_crate_reserved_overload_type_parameter_metadata',
    'support_crate_reserved_argument_metadata'
  ]) {
    const result = compileNegativeFixture(fixture)
    assert.ifError(result.error)
    assert.notEqual(result.status, 0, `${fixture} unexpectedly compiled`)
    assert.match(transcript(result), /\[HXRS-METADATA-PLACEMENT\].*only on an extern class/)
  }
})

test('a repeated declaration must be exactly equal after normalization', () => {
  const declaration = supportCrateSource().replace(/\nclass Main[\s\S]*$/, '')
  const second = declaration
    .replace('extern class PageSize', 'extern class PageSizeAgain')
    .replace('::PageSize")', '::PageSizeAgain")')
    .replace('sourceRoot: "native/native_page_size_support"', 'sourceRoot: "native/other_support"')
  const source = `${declaration}\n${second}\nclass Main { static function main():Void {} }\n`
  const result = compileSupportCrateSource(source)
  assert.ifError(result.error)
  assert.notEqual(result.status, 0, 'conflicting declarations unexpectedly merged')
  assert.match(transcript(result), /\[HXRS-METADATA-VALUE\].*Conflicting `@:rustSupportCrate` declaration/)
})

test('a complete source bundle is published and called through generated Cargo output on macOS arm64', { skip: process.platform !== 'darwin' || process.arch !== 'arm64' }, () => {
  const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'support_crate_admitted_source')
  const output = path.join(fixtureRoot, 'out')
  const repeatOutput = path.join(fixtureRoot, 'out_repeat')
  const hostileRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'hxrs-support-hostile-cargo-'))
  const hostileCargoHome = path.join(hostileRoot, 'cargo-home')
  const wrapperMarker = path.join(hostileRoot, 'ambient-rustc-wrapper-ran')
  const hostileWrapper = path.join(hostileRoot, 'rustc-wrapper')
  fs.mkdirSync(hostileCargoHome)
  fs.writeFileSync(path.join(hostileCargoHome, 'config.toml'), '[net]\noffline = false\n')
  fs.writeFileSync(hostileWrapper, `#!/bin/sh\nprintf x > '${wrapperMarker}'\nexit 97\n`, { mode: 0o700 })
  const hostileEnvironment = {
    ...process.env,
    CARGO_HOME: hostileCargoHome,
    RUSTC_WRAPPER: hostileWrapper
  }
  fs.rmSync(output, { recursive: true, force: true })
  fs.rmSync(repeatOutput, { recursive: true, force: true })
  try {
    const result = spawnSync(haxe, ['compile.hxml'], {
      cwd: fixtureRoot,
      encoding: 'utf8',
      env: hostileEnvironment
    })
    assert.ifError(result.error)
    assert.equal(result.status, 0, transcript(result))
    assert.equal(fs.existsSync(wrapperMarker), false,
      'private support validation inherited an ambient rustc wrapper')
    assert.doesNotMatch(transcript(result), /\/private\/|\/Users\//,
      'support-crate publication leaked a machine-local source path')

    const rootManifest = fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8')
    const supportManifestPath = path.join(output, 'support-crates', 'sample_support', 'Cargo.toml')
    const supportManifest = fs.readFileSync(supportManifestPath, 'utf8')
    const mainSource = fs.readFileSync(path.join(output, 'src', 'main.rs'), 'utf8')
    assert.match(rootManifest, /sample_support = \{ path = "support-crates\/sample_support" \}/)
    assert.match(rootManifest, /\[workspace\][\s\S]*members = \["support-crates\/sample_support"\]/)
    assert.match(rootManifest, /\[workspace\][\s\S]*resolver = "3"/)
    assert.match(mainSource, /#!\[forbid\(unsafe_code\)\]/)
    assert.match(supportManifest, /^autobins = false$/m)
    assert.match(supportManifest, /^autoexamples = false$/m)
    assert.match(supportManifest, /^autotests = false$/m)
    assert.match(supportManifest, /^autobenches = false$/m)

    const metadata = cargoMetadata(path.join(output, 'Cargo.toml'))
    const supportPackage = metadata.packages.find(pkg => pkg.name === 'sample_support')
    assert.notEqual(supportPackage, undefined)
    assert.deepEqual(
      supportPackage.targets.map(target => ({ name: target.name, kind: target.kind })),
      [{ name: 'sample_support', kind: ['lib'] }],
      'Cargo must expose exactly the compiler-owned support library target'
    )

    const mutatedManifest = supportManifest.replace(/^autobins = false\n/m, '')
    fs.writeFileSync(supportManifestPath, mutatedManifest)
    const mutatedMetadata = cargoMetadata(path.join(output, 'Cargo.toml'))
    const mutatedSupportPackage = mutatedMetadata.packages.find(pkg => pkg.name === 'sample_support')
    assert.notEqual(mutatedSupportPackage, undefined)
    assert.ok(mutatedSupportPackage.targets.some(target => target.kind.includes('bin')),
      'the observer must fail open if autobins no longer closes Cargo target discovery')
    fs.writeFileSync(supportManifestPath, supportManifest)

    for (const relative of ['Cargo.toml', 'src/platform/mod.rs']) {
      assert.deepEqual(
        fs.readFileSync(path.join(output, 'support-crates', 'sample_support', relative)),
        fs.readFileSync(path.join(fixtureRoot, 'native', 'sample_support', relative)),
        `published ${relative} did not match the admitted source bytes`
      )
    }
    assert.deepEqual(
      fs.readFileSync(path.join(output, 'support-crates', 'sample_support', 'src/lib.rs')),
      Buffer.concat([
        Buffer.from('#![allow(unsafe_code)]\n'),
        fs.readFileSync(path.join(fixtureRoot, 'native', 'sample_support', 'src/lib.rs'))
      ]),
      'published lib.rs did not apply the compiler-owned unsafe policy to the admitted bytes'
    )

    const planBytes = fs.readFileSync(path.join(output, 'support-crates', 'plan.json'))
    const plan = JSON.parse(planBytes)
    assert.equal(plan.schemaVersion, 2)
    assert.deepEqual(plan.crates.map(crate => crate.name), ['sample_support'])
    assert.deepEqual(plan.crates[0].owners, ['supportcrateadmitted.SampleSupportApi'])
    assert.deepEqual(plan.crates[0].targets, ['*'])
    assert.equal(plan.crates[0].unsafePolicy, 'audited')
    assert.match(plan.crates[0].contentIdentity, /^sha256:[0-9a-f]{64}$/)
    assert.deepEqual(plan.crates[0].files.map(file => file.path), [
      'Cargo.toml',
      'src/bin/tool.rs',
      'src/lib.rs',
      'src/main.rs',
      'src/platform/mod.rs'
    ])
    assert.deepEqual(plan.governedDependencies, [])
    for (const file of plan.crates[0].files) {
      const sourceBytes = fs.readFileSync(path.join(fixtureRoot, 'native', 'sample_support', file.path))
      const emittedBytes = fs.readFileSync(path.join(output, 'support-crates', 'sample_support', file.path))
      assert.equal(file.sourceSize, sourceBytes.length)
      assert.equal(file.sourceSha256, crypto.createHash('sha256').update(sourceBytes).digest('hex'))
      assert.equal(file.emittedSize, emittedBytes.length)
      assert.equal(file.emittedSha256, crypto.createHash('sha256').update(emittedBytes).digest('hex'))
    }
    assert.doesNotMatch(planBytes.toString('utf8'), /\/private\/|\/Users\//)

    const executionBytes = fs.readFileSync(path.join(output, 'support-crates', 'execution-plan.json'))
    const execution = JSON.parse(executionBytes)
    assert.equal(execution.schemaVersion, 1)
    assert.equal(execution.offline, true)
    assert.equal(execution.locked, true)
    assert.equal(execution.target, 'aarch64-apple-darwin')
    assert.match(execution.cargoVersion, /^\d+\.\d+\.\d+$/)
    assert.equal(execution.rustcVersion, execution.cargoVersion)
    assert.match(execution.cargoSha256, /^[0-9a-f]{64}$/)
    assert.match(execution.rustcSha256, /^[0-9a-f]{64}$/)
    assert.deepEqual(execution.packages.map(value => value.name), ['sample_support'])
    assert.ok(execution.rustcInputs.some(value =>
      value.path === 'support-crates/sample_support/src/lib.rs'))
    assert.ok(execution.rustcInputs.every(value => value.path.startsWith('support-crates/')))
    assert.doesNotMatch(executionBytes.toString('utf8'), /\/private\/|\/Users\//)
    const executionLock = fs.readFileSync(path.join(output, 'support-crates', 'execution.Cargo.lock'))
    assert.equal(
      crypto.createHash('sha256').update(executionLock).digest('hex'),
      execution.lockSha256,
      'the published private lock differs from the validated execution record'
    )
    const mutatedLock = Buffer.from(executionLock)
    mutatedLock[Math.floor(mutatedLock.length / 2)] ^= 1
    assert.notEqual(crypto.createHash('sha256').update(mutatedLock).digest('hex'), execution.lockSha256,
      'the execution-lock observer did not detect changed bytes')

    const generatedFiles = fs.readFileSync(path.join(output, '_GeneratedFiles.json'), 'utf8')
    assert.match(generatedFiles, /support-crates\/sample_support\/src\/lib\.rs/)
    assert.match(generatedFiles, /support-crates\/plan\.json/)
    assert.match(generatedFiles, /support-crates\/execution\.Cargo\.lock/)
    assert.match(generatedFiles, /support-crates\/execution-plan\.json/)

    const repeated = spawnSync(haxe, ['compile.hxml', '-D', 'rust_output=out_repeat'], {
      cwd: fixtureRoot,
      encoding: 'utf8',
      env: hostileEnvironment
    })
    assert.ifError(repeated.error)
    assert.equal(repeated.status, 0, transcript(repeated))
    assert.deepEqual(
      snapshotTree(repeatOutput, true),
      snapshotTree(output, true),
      'two cold compilers produced different support-crate projects'
    )

    const formatResult = spawnSync(cargo, [
      'fmt',
      '--manifest-path', path.join(output, 'Cargo.toml'),
      '--all',
      '--',
      '--check'
    ], {
      cwd: fixtureRoot,
      encoding: 'utf8',
      env: process.env
    })
    assert.ifError(formatResult.error)
    assert.equal(formatResult.status, 0, transcript(formatResult))

    for (const [subcommand, extraArgs] of [
      ['check', ['--workspace']],
      ['clippy', ['--workspace', '--all-targets', '--', '-D', 'warnings']],
      ['run', ['--quiet']]
    ]) {
      const cargoResult = spawnSync(cargo, [
        subcommand,
        '--manifest-path', path.join(output, 'Cargo.toml'),
        '--offline',
        ...extraArgs
      ], {
        cwd: fixtureRoot,
        encoding: 'utf8',
        env: process.env
      })
      assert.ifError(cargoResult.error)
      assert.equal(cargoResult.status, 0, transcript(cargoResult))
    }
  } finally {
    fs.rmSync(output, { recursive: true, force: true })
    fs.rmSync(repeatOutput, { recursive: true, force: true })
    fs.rmSync(hostileRoot, { recursive: true, force: true })
  }
})

test('the shipped support dependency policy binds every governed source byte', () => {
  const policyRoot = path.join(repoRoot, 'native', 'support-crate-admission', 'darwin-arm64')
  const policy = JSON.parse(fs.readFileSync(path.join(policyRoot, 'support-dependency-policy.json'), 'utf8'))
  assert.equal(policy.schemaVersion, 1)
  assert.deepEqual(policy.packages.map(value => ({
    name: value.name,
    version: value.version,
    requestVersion: value.requestVersion,
    defaultFeatures: value.defaultFeatures,
    features: value.features,
    license: value.license
  })), [{
    name: 'cfg-if',
    version: '1.0.4',
    requestVersion: '=1.0.4',
    defaultFeatures: false,
    features: [],
    license: 'MIT'
  }])

  for (const governedPackage of policy.packages) {
    for (const file of governedPackage.files) {
      const bytes = fs.readFileSync(path.join(policyRoot, governedPackage.relativeRoot, file.path))
      assert.equal(bytes.length, file.size)
      assert.equal(crypto.createHash('sha256').update(bytes).digest('hex'), file.sha256)
      const mutated = Buffer.from(bytes)
      mutated[Math.floor(mutated.length / 2)] ^= 1
      assert.notEqual(crypto.createHash('sha256').update(mutated).digest('hex'), file.sha256,
        `the ${governedPackage.name}/${file.path} observer did not detect changed bytes`)
    }
  }

  assert.deepEqual(
    fs.readFileSync(path.join(policyRoot, 'support-dependencies', 'cfg-if-1.0.4', 'src', 'lib.rs')),
    fs.readFileSync(path.join(repoRoot, 'tools', 'support-crate-admission-helper', 'vendor', 'cfg-if-1.0.4', 'src', 'lib.rs')),
    'the governed cfg-if source must stay byte-identical to the already reviewed vendored source'
  )
})

test('support-crate publication rejects opaque Cargo input and dependency-name collisions before output', {
  skip: process.platform !== 'darwin' || process.arch !== 'arm64'
}, () => {
  const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'support_crate_admitted_source')
  const output = path.join(fixtureRoot, 'out')
  const cases = [
    ['whole Cargo manifest', ['-D', 'rust_cargo_toml=missing.toml'], /\[HXRS-CARGO-DEPENDENCY-CONFLICT\]/],
    ['inline dependency text', ['-D', 'rust_cargo_deps=opaque_support = "=1.0.0"'], /\[HXRS-CARGO-DEPENDENCY-CONFLICT\]/],
    ['dependency text file', ['-D', 'rust_cargo_deps_file=missing.toml'], /\[HXRS-CARGO-DEPENDENCY-CONFLICT\]/],
    ['raw rustCargo metadata', ['-D', 'support_crate_raw_cargo'], /\[HXRS-CARGO-DEPENDENCY-CONFLICT\]/],
    ['structured dependency name', ['-D', 'support_crate_structured_collision'], /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\]/],
    ['application crate name', ['-D', 'rust_crate=sample_support'], /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\]/]
  ]

  for (const [name, extraArgs, expected] of cases) {
    fs.rmSync(output, { recursive: true, force: true })
    const result = spawnSync(haxe, ['compile.hxml', ...extraArgs], {
      cwd: fixtureRoot,
      encoding: 'utf8',
      env: process.env
    })
    assert.ifError(result.error)
    assert.notEqual(result.status, 0, `${name} unexpectedly compiled`)
    assert.match(transcript(result), expected, name)
    assert.equal(fs.existsSync(output), false, `${name} changed public output`)
  }
})

test('support-crate publication consumes admitted bytes without reopening authored source paths', () => {
  const source = fs.readFileSync(
    path.join(repoRoot, 'src', 'reflaxe', 'rust', 'emit', 'SupportCrateProjectEmitter.hx'),
    'utf8'
  )
  assert.doesNotMatch(source, /sys\.FileSystem|sys\.io\.File|Context\.resolvePath|Context\.getClassPath|File\.getContent/)
})

test('Cargo namespace validation runs before the native admission helper', () => {
  const source = fs.readFileSync(
    path.join(repoRoot, 'src', 'reflaxe', 'rust', 'RustCompiler.hx'),
    'utf8'
  )
  const collection = source.indexOf('CargoMetaRegistry.collectKept(program.kept);')
  const validation = source.indexOf('validateCargoDependencyNamespaces(parsedSupportCrates);')
  const helper = source.indexOf('SupportCrateAdmissionHelperLocator.locate(supportCrateAdmissionPackageRoot)')
  assert.notEqual(collection, -1)
  assert.notEqual(validation, -1)
  assert.notEqual(helper, -1)
  assert.ok(collection < validation && validation < helper,
    'typed Cargo names must be collected and validated before native source admission')
})

test('Cargo namespace planning includes every generated root module before source admission', () => {
  const supportDeclaration = `
@:rustSupportCrate({
  name: "sample_support",
  sourceRoot: "native/sample_support",
  unsafePolicy: "forbid",
  targets: ["*"],
  dependencies: []
})
@:native("sample_support::Api")
extern class SupportApi { public static function answer():Int; }
`
  const cases = [
    {
      name: 'support crate versus generated flat class module',
      files: {
        'Main.hx': supportDeclaration
          .replaceAll('sample_support', 'generated_collision') + `
class GeneratedCollision { public function new() {} }
class Main { static function main():Void { new GeneratedCollision(); SupportApi.answer(); } }
`
      },
      extraArgs: []
    },
    {
      name: 'structured dependency versus generated flat class module',
      files: {
        'Main.hx': `@:rustCargo({name: "generated_collision", version: "=1.0.0"})\n${supportDeclaration}
class GeneratedCollision { public function new() {} }
class Main { static function main():Void { new GeneratedCollision(); SupportApi.answer(); } }
`
      },
      extraArgs: []
    },
    {
      name: 'dependency versus nested physical root',
      files: {
        'Main.hx': `@:rustCargo({name: "nested", version: "=1.0.0"})\n${supportDeclaration}
class Main { static function main():Void { new nested.feature.Worker(); SupportApi.answer(); } }
`,
        'nested/feature/Worker.hx': 'package nested.feature; class Worker { public function new() {} }\n'
      },
      extraArgs: ['-D', 'rust_nested_modules']
    },
    {
      name: 'dependency versus nested compatibility alias',
      files: {
        'Main.hx': `@:rustCargo({name: "nested_feature_worker", version: "=1.0.0"})\n${supportDeclaration}
class Main { static function main():Void { new nested.feature.Worker(); SupportApi.answer(); } }
`,
        'nested/feature/Worker.hx': 'package nested.feature; class Worker { public function new() {} }\n'
      },
      extraArgs: ['-D', 'rust_nested_modules']
    }
  ]

  for (const fixture of cases) {
    const result = compileSupportProject(fixture)
    assert.ifError(result.error)
    assert.notEqual(result.status, 0, `${fixture.name} unexpectedly compiled`)
    assert.match(transcript(result), /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\]/, fixture.name)
    assert.doesNotMatch(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/,
      `${fixture.name} reached native source admission`)
    assert.equal(result.outputExists, false, `${fixture.name} changed public output`)
  }
})

test('Cargo namespace planning includes metadata and define extra Rust modules before source admission', () => {
  const declaration = `
@:rustSupportCrate({
  name: "sample_support",
  sourceRoot: "native/sample_support",
  unsafePolicy: "forbid",
  targets: ["*"],
  dependencies: []
})
@:native("sample_support::Api")
extern class SupportApi { public static function answer():Int; }
`
  const extraModule = 'pub struct Api; impl Api { pub fn answer() -> i32 { 7 } }\n'
  const cases = [
    {
      name: 'metadata extra module versus support crate',
      files: {
        'Main.hx': `@:rustExtraSrc("extra/sample_support.rs")\n${declaration}
class Main { static function main():Void { SupportApi.answer(); } }
`,
        'extra/sample_support.rs': extraModule
      },
      extraArgs: []
    },
    {
      name: 'define extra module versus support crate',
      files: {
        'Main.hx': `${declaration}\nclass Main { static function main():Void { SupportApi.answer(); } }\n`,
        'extra/sample_support.rs': extraModule
      },
      extraArgs: ['-D', 'rust_extra_src=extra']
    }
  ]

  for (const fixture of cases) {
    const result = compileSupportProject(fixture)
    assert.ifError(result.error)
    assert.notEqual(result.status, 0, `${fixture.name} unexpectedly compiled`)
    assert.match(transcript(result), /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\]/, fixture.name)
    assert.doesNotMatch(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/,
      `${fixture.name} reached native source admission`)
    assert.equal(result.outputExists, false, `${fixture.name} changed public output`)
  }
})

test('source admission rejects malformed bundle authority on macOS arm64', { skip: process.platform !== 'darwin' || process.arch !== 'arm64' }, () => {
  const cases = [
    {
      name: 'manifest mismatch',
      mutate: root => fs.appendFileSync(path.join(root, 'Cargo.toml'), '\n[workspace]\n')
    },
    {
      name: 'non-canonical Rust line endings',
      mutate: root => fs.writeFileSync(path.join(root, 'src', 'lib.rs'), 'pub fn answer() -> i32 { 42 }\r\n')
    },
    {
      name: 'forbidden root build script',
      mutate: root => fs.writeFileSync(path.join(root, 'build.rs'), 'fn main() {}\n')
    },
    {
      name: 'empty source directory',
      mutate: root => fs.mkdirSync(path.join(root, 'src', 'empty'))
    },
    {
      name: 'hard-linked source file',
      mutate: root => fs.linkSync(path.join(root, 'src', 'lib.rs'), path.join(root, 'src', 'alias.rs'))
    }
  ]

  for (const fixture of cases) {
    const result = compileAdmittedSourceFixture(fixture.mutate)
    assert.ifError(result.error)
    assert.notEqual(result.status, 0, `${fixture.name} unexpectedly compiled`)
    assert.match(transcript(result), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/, fixture.name)
    assert.doesNotMatch(transcript(result), /\/private\/|\/Users\//,
      `${fixture.name} leaked a machine-local source path`)
    assert.equal(result.outputExists, false, `${fixture.name} created Cargo or Rust output`)
  }
})

test('support publication rejects every external rustc input form before output', {
  skip: process.platform !== 'darwin' || process.arch !== 'arm64'
}, () => {
  const cases = [
    {
      name: 'relative path module',
      source: outsidePath => [
        `#[path = "${['..', '..', '..', 'outside.rs'].join('/')}"]`,
        'mod outside;',
        'pub struct Api;',
        'impl Api { pub fn answer() -> i32 { outside::answer() } }',
        ''
      ].join('\n')
    },
    {
      name: 'absolute path module',
      source: outsidePath => [
        `#[path = ${JSON.stringify(outsidePath)}]`,
        'mod outside;',
        'pub struct Api;',
        'impl Api { pub fn answer() -> i32 { outside::answer() } }',
        ''
      ].join('\n')
    },
    {
      name: 'source include',
      source: outsidePath => [
        `include!(${JSON.stringify(outsidePath)});`,
        'pub struct Api;',
        'impl Api { pub fn answer() -> i32 { outside_answer() } }',
        ''
      ].join('\n')
    },
    {
      name: 'byte include',
      source: outsidePath => [
        `const OUTSIDE: &[u8] = include_bytes!(${JSON.stringify(outsidePath)});`,
        'pub struct Api;',
        'impl Api { pub fn answer() -> i32 { OUTSIDE.len() as i32 } }',
        ''
      ].join('\n')
    },
    {
      name: 'macro-computed include',
      source: outsidePath => [
        `include!(concat!(${JSON.stringify(path.dirname(outsidePath))}, "/outside.rs"));`,
        'pub struct Api;',
        'impl Api { pub fn answer() -> i32 { outside_answer() } }',
        ''
      ].join('\n')
    }
  ]

  for (const fixture of cases) {
    const result = compileAdmittedSourceFixture((crateRoot, fixtureRoot) => {
      const outsidePath = path.join(fixtureRoot, 'outside.rs')
      fs.writeFileSync(outsidePath, [
        'pub fn answer() -> i32 { 99 }',
        'pub fn outside_answer() -> i32 { answer() }',
        ''
      ].join('\n'))
      fs.writeFileSync(path.join(crateRoot, 'src', 'lib.rs'), fixture.source(outsidePath))
    })
    assert.ifError(result.error)
    assert.notEqual(result.status, 0, `${fixture.name} unexpectedly published`)
    assert.match(transcript(result), /\[HXRS-SUPPORT-CRATE-EXECUTION-CLOSURE\]/, fixture.name)
    assert.equal(result.outputExists, false, `${fixture.name} changed public output`)
  }
})

test('support-crate request planning stays isolated through a warm compiler server', async () => {
  const port = await unusedLoopbackPort()
  const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'support_crate_warm_lifecycle')
  const output = path.join(fixtureRoot, 'out')
  const compilerServer = spawn(haxeServer, ['--wait', String(port)], {
    cwd: repoRoot,
    stdio: ['ignore', 'pipe', 'pipe'],
    env: process.env
  })

  try {
    await waitForCompilerServer(port, compilerServer)

    const safeFirst = compileThroughServer(port, fixtureRoot, false)
    assert.ifError(safeFirst.error)
    assert.equal(safeFirst.status, 0, transcript(safeFirst))
    const safeTree = snapshotTree(output)
    const stableSafeTree = snapshotTree(output, true)
    const safeMain = fs.readFileSync(path.join(output, 'src', 'main.rs'))

    const reservedFirst = compileThroughServer(port, fixtureRoot, true)
    assert.ifError(reservedFirst.error)
    assert.notEqual(reservedFirst.status, 0, 'reserved metadata unexpectedly compiled through the warm server')
    assert.match(transcript(reservedFirst), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
    assert.deepEqual(snapshotTree(output), safeTree,
      'the first rejected warm request changed the accepted output tree')

    const safeSecond = compileThroughServer(port, fixtureRoot, false)
    assert.ifError(safeSecond.error)
    assert.equal(safeSecond.status, 0, transcript(safeSecond))
    assert.deepEqual(fs.readFileSync(path.join(output, 'src', 'main.rs')), safeMain,
      'the second safe compile changed generated main.rs')
    const safeSecondTree = snapshotTree(output)
    assert.deepEqual(snapshotTree(output, true), stableSafeTree,
      'the safe warm compile changed the complete generated output tree')

    const reservedSecond = compileThroughServer(port, fixtureRoot, true)
    assert.ifError(reservedSecond.error)
    assert.notEqual(reservedSecond.status, 0, 'the repeated reserved request unexpectedly compiled')
    assert.match(transcript(reservedSecond), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
    assert.deepEqual(snapshotTree(output), safeSecondTree,
      'the repeated rejected warm request changed the accepted output tree')
  } finally {
    fs.rmSync(output, { recursive: true, force: true })
    compilerServer.kill('SIGTERM')
    await new Promise(resolve => {
      if (compilerServer.exitCode !== null) return resolve()
      compilerServer.once('exit', resolve)
      setTimeout(() => {
        compilerServer.kill('SIGKILL')
        resolve()
      }, 2000).unref()
    })
  }
})

test('the warm compiler keeps its package helper anchor across caller directories', {
  skip: process.platform !== 'darwin' || process.arch !== 'arm64'
}, async () => {
  const port = await unusedLoopbackPort()
  const sourceRoot = path.join(repoRoot, 'test', 'contract', 'support_crate_admitted_source')
  const cacheRoot = path.join(repoRoot, '.cache')
  fs.mkdirSync(cacheRoot, { recursive: true })
  const scratch = fs.mkdtempSync(path.join(cacheRoot, 'hxrs-admission-anchor-'))
  const firstCaller = path.join(scratch, 'first')
  const secondCaller = path.join(scratch, 'nested', 'second')
  const shadowRoot = path.join(scratch, 'shadow')
  const shadowHelper = path.join(
    shadowRoot,
    'native',
    'support-crate-admission',
    'darwin-arm64',
    'hxrs-support-crate-admission'
  )
  const shadowMarker = path.join(scratch, 'shadow-was-run')
  fs.mkdirSync(firstCaller, { recursive: true })
  fs.mkdirSync(secondCaller, { recursive: true })
  fs.mkdirSync(path.dirname(shadowHelper), { recursive: true })
  fs.writeFileSync(shadowHelper, `#!/bin/sh\ntouch '${shadowMarker}'\nexit 1\n`, { mode: 0o700 })
  const compilerServer = spawn(haxeServer, ['--wait', String(port)], {
    cwd: repoRoot,
    stdio: ['ignore', 'pipe', 'pipe'],
    env: process.env
  })

  try {
    await waitForCompilerServer(port, compilerServer)
    for (const callerRoot of [firstCaller, secondCaller, firstCaller]) {
      const result = compileAdmittedSourceThroughServer(port, callerRoot, sourceRoot, shadowRoot)
      assert.ifError(result.error)
      assert.equal(result.status, 0, transcript(result))
      assert.doesNotMatch(transcript(result), /HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE/)
      assert.equal(fs.existsSync(path.join(callerRoot, 'out', 'support-crates', 'sample_support', 'src', 'lib.rs')), true)
    }
    assert.equal(fs.existsSync(shadowMarker), false,
      'a caller classpath replaced the package-owned admission helper')
  } finally {
    compilerServer.kill('SIGTERM')
    await new Promise(resolve => {
      if (compilerServer.exitCode !== null) return resolve()
      compilerServer.once('exit', resolve)
      setTimeout(() => {
        compilerServer.kill('SIGKILL')
        resolve()
      }, 2000).unref()
    })
    fs.rmSync(scratch, { recursive: true, force: true })
  }
})

test('warm publication is repeatable, failed requests preserve it, and safe requests remove stale support files', {
  skip: process.platform !== 'darwin' || process.arch !== 'arm64'
}, async () => {
  const port = await unusedLoopbackPort()
  const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'support_crate_warm_publication')
  const output = path.join(fixtureRoot, 'out')
  fs.rmSync(output, { recursive: true, force: true })
  const compilerServer = spawn(haxeServer, ['--wait', String(port)], {
    cwd: repoRoot,
    stdio: ['ignore', 'pipe', 'pipe'],
    env: process.env
  })

  try {
    await waitForCompilerServer(port, compilerServer)

    const compileMode = (...defines) => spawnSync(haxe, [
      '--connect', String(port),
      'compile.hxml',
      ...defines.flatMap(define => ['-D', define])
    ], {
      cwd: fixtureRoot,
      encoding: 'utf8',
      env: process.env
    })

    const compileModeWithCrateName = (crateName, ...defines) => spawnSync(haxe, [
      '--connect', String(port),
      'compile.hxml',
      ...defines.flatMap(define => ['-D', define]),
      '--macro', `haxe.macro.Compiler.define("rust_crate", ${JSON.stringify(crateName)})`
    ], {
      cwd: fixtureRoot,
      encoding: 'utf8',
      env: process.env
    })

    const compileRuntimeMode = (...defines) => spawnSync(haxe, [
      '--connect', String(port),
      'compile.runtime.hxml',
      ...defines.flatMap(define => ['-D', define])
    ], {
      cwd: fixtureRoot,
      encoding: 'utf8',
      env: process.env
    })

    const supportFirst = compileMode('support_crate_enabled')
    assert.ifError(supportFirst.error)
    assert.equal(supportFirst.status, 0, transcript(supportFirst))
    const firstTree = snapshotTree(output, true)

    const legalHyphenatedName = compileMode('support_crate_enabled', 'rust_crate=legal-app')
    assert.ifError(legalHyphenatedName.error)
    assert.equal(legalHyphenatedName.status, 0, transcript(legalHyphenatedName))
    assert.match(fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8'), /^name = "legal-app"$/m)
    const legalTree = snapshotTree(output, true)

    for (const dependencyName of ['std', 'core', 'alloc', 'test', 'crate', 'self', 'super']) {
      for (const owner of ['root', 'support']) {
        const reserved = compileMode('support_crate_enabled', `${owner}_dependency_${dependencyName}`)
        assert.ifError(reserved.error)
        assert.notEqual(reserved.status, 0,
          `${owner} dependency key ${dependencyName} unexpectedly compiled`)
        assert.match(transcript(reserved), /\[HXRS-CARGO-DEPENDENCY-KEY\]/)
        assert.deepEqual(snapshotTree(output, true), legalTree,
          `${owner} dependency key ${dependencyName} changed accepted output`)
        assert.doesNotMatch(fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8'),
          new RegExp(`^${dependencyName}\\s*=`, 'm'))
      }
    }

    const legalRootDependency = compileMode('support_crate_enabled', 'root_dependency_serde_json')
    assert.ifError(legalRootDependency.error)
    assert.equal(legalRootDependency.status, 0, transcript(legalRootDependency))
    assert.match(fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8'), /^serde_json = /m)

    const legalSupportDependency = compileMode('support_crate_enabled', 'support_crate_registry_key_binding')
    assert.ifError(legalSupportDependency.error)
    assert.equal(legalSupportDependency.status, 0, transcript(legalSupportDependency))
    assert.match(fs.readFileSync(path.join(output, 'support-crates', 'sample_support', 'Cargo.toml'), 'utf8'),
      /^cfg_if = \{ package = "cfg-if", path = "\.\.\/\.\.\/support-dependencies\/cfg-if-1\.0\.4"/m)
    const governedDependencyTree = snapshotTree(output, true)

    for (const rejectedDependency of [
      'support_dependency_serde_json',
      'support_dependency_cfg_if_wrong_version',
      'support_dependency_cfg_if_wrong_features',
      'support_dependency_cfg_if_default_features'
    ]) {
      const rejected = compileMode('support_crate_enabled', rejectedDependency)
      assert.ifError(rejected.error)
      assert.notEqual(rejected.status, 0,
        `${rejectedDependency} unexpectedly reached public output`)
      assert.match(transcript(rejected), /\[HXRS-SUPPORT-CRATE-EXECUTION-CLOSURE\]/)
      assert.deepEqual(snapshotTree(output, true), governedDependencyTree,
        `${rejectedDependency} changed the last accepted governed dependency output`)
    }

    const restoreAfterDependencyKeys = compileMode('support_crate_enabled', 'rust_crate=legal-app')
    assert.ifError(restoreAfterDependencyKeys.error)
    assert.equal(restoreAfterDependencyKeys.status, 0, transcript(restoreAfterDependencyKeys))
    assert.deepEqual(snapshotTree(output, true), legalTree,
      'restoring the accepted project after dependency-key checks changed its bytes')

    const invalidApplicationNames = [
      'bad"name',
      'bad\n[dependencies]\ninjected = { path = "../ambient" }',
      'bad]name',
      'bad#name',
      'bad name',
      'bad/name',
      'bad\\name',
      '-bad',
      'bad-',
      '_bad',
      'bad_'
    ]
    for (const crateName of invalidApplicationNames) {
      const invalidName = compileModeWithCrateName(crateName, 'support_crate_enabled')
      assert.ifError(invalidName.error)
      assert.notEqual(invalidName.status, 0, `invalid application crate name ${JSON.stringify(crateName)} unexpectedly compiled`)
      assert.match(transcript(invalidName), /\[HXRS-CARGO-PACKAGE-NAME\]/)
      assert.deepEqual(snapshotTree(output, true), legalTree,
        `invalid application crate name ${JSON.stringify(crateName)} changed accepted output`)
      assert.doesNotMatch(fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8'), /injected|ambient/)
    }

    for (const collisionDefine of [
      'support_crate_structured_collision_forward',
      'support_crate_structured_collision_reverse'
    ]) {
      const collision = compileMode('support_crate_enabled', collisionDefine)
      assert.ifError(collision.error)
      assert.notEqual(collision.status, 0, `${collisionDefine} unexpectedly compiled`)
      assert.match(transcript(collision), /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\].*`foo-bar`.*`foo_bar`.*`foo_bar`/)
      assert.deepEqual(snapshotTree(output, true), legalTree,
        `${collisionDefine} changed the last accepted output`)
    }

    for (const collisionDefine of [
      'support_crate_registry_collision_forward',
      'support_crate_registry_collision_reverse'
    ]) {
      const collision = compileMode('support_crate_enabled', collisionDefine)
      assert.ifError(collision.error)
      assert.notEqual(collision.status, 0, `${collisionDefine} unexpectedly compiled`)
      assert.match(transcript(collision),
        /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\].*`foo-bar`.*`foo_bar`.*`foo_bar`.*support crate `sample_support`/)
      assert.deepEqual(snapshotTree(output, true), legalTree,
        `${collisionDefine} changed the stable compiler-owned output`)
    }

    const nonCollision = compileMode('support_crate_enabled', 'support_crate_structured_non_collision')
    assert.ifError(nonCollision.error)
    assert.equal(nonCollision.status, 0, transcript(nonCollision))

    const boundRegistryKeys = compileMode('support_crate_enabled', 'support_crate_registry_key_binding')
    assert.ifError(boundRegistryKeys.error)
    assert.equal(boundRegistryKeys.status, 0, transcript(boundRegistryKeys))
    const boundRootManifest = fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8')
    const boundSupportManifest = fs.readFileSync(path.join(output, 'support-crates', 'sample_support', 'Cargo.toml'), 'utf8')
    assert.doesNotMatch(boundRootManifest, /^cfg_if\s*=/m)
    assert.match(boundSupportManifest,
      /^cfg_if = \{ package = "cfg-if", path = "\.\.\/\.\.\/support-dependencies\/cfg-if-1\.0\.4"/m,
      'the generated support dependency key must bind the normalized Rust identity to reviewed local bytes')
    assert.doesNotMatch(boundSupportManifest, /^cfg-if\s*=/m)
    const governedRoot = path.join(output, 'support-dependencies', 'cfg-if-1.0.4')
    assert.equal(fs.existsSync(path.join(governedRoot, 'src', 'lib.rs')), true)
    const governedManifest = fs.readFileSync(path.join(governedRoot, 'Cargo.toml'), 'utf8')
    assert.match(governedManifest, /^\[lib\]\npath = "src\/lib\.rs"$/m)
    assert.match(governedManifest, /^\[dependencies\]\n$/m)
    assert.doesNotMatch(governedManifest, /^(build|links)\s*=|^proc-macro\s*=|^\[build-dependencies\]|^\[dev-dependencies\]/m,
      'compiler-rendered governed dependencies must not gain native code or dependency authority')
    const governedPlan = JSON.parse(fs.readFileSync(path.join(output, 'support-crates', 'plan.json'), 'utf8'))
    assert.equal(governedPlan.schemaVersion, 2)
    assert.deepEqual(governedPlan.governedDependencies.map(value => ({
      name: value.name,
      version: value.version,
      license: value.license,
      outputRoot: value.outputRoot,
      files: value.files.map(file => file.path)
    })), [{
      name: 'cfg-if',
      version: '1.0.4',
      license: 'MIT',
      outputRoot: 'support-dependencies/cfg-if-1.0.4',
      files: ['LICENSE-MIT', 'src/lib.rs']
    }])
    const governedExecution = JSON.parse(fs.readFileSync(
      path.join(output, 'support-crates', 'execution-plan.json'), 'utf8'))
    assert.deepEqual(governedExecution.packages.map(value => value.name), ['cfg-if', 'sample_support'])
    assert.ok(governedExecution.rustcInputs.some(value =>
      value.path === 'support-dependencies/cfg-if-1.0.4/src/lib.rs'))
    assert.ok(governedExecution.rustcInputs.some(value =>
      value.path === 'support-crates/sample_support/src/lib.rs'))
    assert.ok(governedExecution.rustcInputs.every(value =>
      value.path.startsWith('support-crates/') || value.path.startsWith('support-dependencies/')))
    const governedLock = fs.readFileSync(path.join(output, 'support-crates', 'execution.Cargo.lock'), 'utf8')
    assert.doesNotMatch(governedLock, /^source\s*=|^checksum\s*=/m)
    const governedMetadata = cargoMetadata(path.join(output, 'Cargo.toml'))
    assert.deepEqual(governedMetadata.packages.map(pkg => pkg.name).sort(), ['cfg-if', 'hx_app', 'sample_support'])
    const governedPackage = governedMetadata.packages.find(pkg => pkg.name === 'cfg-if')
    assert.equal(governedPackage.source, null)
    assert.equal(governedPackage.links, null)
    assert.deepEqual(governedPackage.targets.map(target => ({ name: target.name, kind: target.kind })),
      [{ name: 'cfg_if', kind: ['lib'] }])

    const restoreSupport = compileMode('support_crate_enabled')
    assert.ifError(restoreSupport.error)
    assert.equal(restoreSupport.status, 0, transcript(restoreSupport))
    assert.deepEqual(snapshotTree(output, true), firstTree,
      'restoring the default application crate changed the support publication')

    const openAutoTargets = compileMode('support_crate_enabled', 'support_crate_auto_target_open')
    assert.ifError(openAutoTargets.error)
    assert.notEqual(openAutoTargets.status, 0, 'an authored manifest with open Cargo auto-targets unexpectedly compiled')
    assert.match(transcript(openAutoTargets), /\[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE\]/)
    assert.deepEqual(snapshotTree(output, true), firstTree,
      'the rejected auto-target manifest changed the last accepted public output')

    const rejected = compileMode('support_crate_enabled', 'support_crate_raw_cargo')
    assert.ifError(rejected.error)
    assert.notEqual(rejected.status, 0, 'opaque Cargo input unexpectedly compiled through the warm server')
    assert.match(transcript(rejected), /\[HXRS-CARGO-DEPENDENCY-CONFLICT\]/)
    assert.deepEqual(snapshotTree(output, true), firstTree,
      'a rejected warm request changed the last accepted public output')

    const safe = compileMode()
    assert.ifError(safe.error)
    assert.equal(safe.status, 0, transcript(safe))
    assert.equal(fs.existsSync(path.join(output, 'support-crates', 'plan.json')), false)
    assert.equal(fs.existsSync(path.join(output, 'support-crates', 'sample_support', 'src', 'lib.rs')), false)
    assert.doesNotMatch(fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8'), /sample_support/)

    const supportSecond = compileMode('support_crate_enabled')
    assert.ifError(supportSecond.error)
    assert.equal(supportSecond.status, 0, transcript(supportSecond))
    assert.deepEqual(snapshotTree(output, true), firstTree,
      'repeated warm publication changed the generated project')

    const runtimeAccepted = compileRuntimeMode('support_crate_enabled')
    assert.ifError(runtimeAccepted.error)
    assert.equal(runtimeAccepted.status, 0, transcript(runtimeAccepted))
    const runtimeTree = snapshotTree(output, true)
    assert.match(fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8'), /^hxrt = \{ path = /m)

    const hxrtCollision = compileRuntimeMode('support_crate_enabled', 'support_crate_structured_hxrt_collision')
    assert.ifError(hxrtCollision.error)
    assert.notEqual(hxrtCollision.status, 0, 'structured hxrt dependency unexpectedly compiled')
    assert.match(transcript(hxrtCollision),
      /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\].*compiler-owned `hxrt`.*structured `@:rustCargo` dependency `hxrt`/)
    assert.deepEqual(snapshotTree(output, true), runtimeTree,
      'the rejected runtime hxrt collision changed the stable compiler-owned output')

    const runtimeSafe = compileRuntimeMode()
    assert.ifError(runtimeSafe.error)
    assert.equal(runtimeSafe.status, 0, transcript(runtimeSafe))
    assert.equal(fs.existsSync(path.join(output, 'support-crates', 'plan.json')), false)

    const runtimeSupportAgain = compileRuntimeMode('support_crate_enabled')
    assert.ifError(runtimeSupportAgain.error)
    assert.equal(runtimeSupportAgain.status, 0, transcript(runtimeSupportAgain))
    assert.deepEqual(snapshotTree(output, true), runtimeTree,
      'the runtime support request changed after a rejected collision and safe request')
  } finally {
    fs.rmSync(output, { recursive: true, force: true })
    compilerServer.kill('SIGTERM')
    await new Promise(resolve => {
      if (compilerServer.exitCode !== null) return resolve()
      compilerServer.once('exit', resolve)
      setTimeout(() => {
        compilerServer.kill('SIGKILL')
        resolve()
      }, 2000).unref()
    })
  }
})

test('expression metadata discarded by Haxe cannot request a support crate', () => {
  const fixture = 'support_crate_expression_metadata_ignored'
  const fixtureRoot = path.join(repoRoot, 'test', 'positive', fixture)
  const output = path.join(fixtureRoot, 'out')
  fs.rmSync(output, { recursive: true, force: true })

  try {
    const result = compilePositiveFixture(fixture)
    assert.ifError(result.error)
    assert.equal(result.status, 0, transcript(result))
    assert.equal(fs.existsSync(path.join(output, 'support-crates')), false)
    const manifest = fs.readFileSync(path.join(output, 'Cargo.toml'), 'utf8')
    assert.doesNotMatch(manifest, /native_page_size_support/)
  } finally {
    fs.rmSync(output, { recursive: true, force: true })
  }
})

test('explicit Cargo package selectors bind validated dependency keys to Rust imports', () => {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'hxrs-cargo-key-binding-'))
  const app = path.join(scratch, 'app')
  const legacy = path.join(scratch, 'legacy')
  const shared = path.join(scratch, 'shared')
  const writePackage = (root, packageName, value) => {
    fs.mkdirSync(path.join(root, 'src'), { recursive: true })
    fs.writeFileSync(path.join(root, 'Cargo.toml'), [
      '[package]',
      `name = "${packageName}"`,
      'version = "0.0.0"',
      'edition = "2021"',
      '',
      '[lib]',
      'name = "shared"',
      'path = "src/lib.rs"',
      ''
    ].join('\n'))
    fs.writeFileSync(path.join(root, 'src', 'lib.rs'), `pub fn value() -> i32 { ${value} }\n`)
  }
  const writeAppManifest = includePackageSelectors => {
    const legacySelector = includePackageSelectors ? 'package = "legacy-pkg", ' : ''
    const sharedSelector = includePackageSelectors ? 'package = "shared", ' : ''
    fs.writeFileSync(path.join(app, 'Cargo.toml'), [
      '[package]',
      'name = "key_binding_observer"',
      'version = "0.0.0"',
      'edition = "2021"',
      '',
      '[dependencies]',
      `legacy_pkg = { ${legacySelector}path = "../legacy" }`,
      `shared = { ${sharedSelector}path = "../shared" }`,
      ''
    ].join('\n'))
  }

  try {
    writePackage(legacy, 'legacy-pkg', 20)
    writePackage(shared, 'shared', 22)
    fs.mkdirSync(path.join(app, 'src'), { recursive: true })
    fs.writeFileSync(path.join(app, 'src', 'main.rs'), [
      '#![deny(warnings)]',
      'fn main() {',
      '    assert_eq!(legacy_pkg::value() + shared::value(), 42);',
      '}',
      ''
    ].join('\n'))

    writeAppManifest(true)
    const checked = spawnSync(cargo, ['check', '--quiet'], { cwd: app, encoding: 'utf8', env: process.env })
    assert.ifError(checked.error)
    assert.equal(checked.status, 0, transcript(checked))
    const linted = spawnSync(cargo, ['clippy', '--quiet', '--', '-D', 'warnings'], {
      cwd: app,
      encoding: 'utf8',
      env: process.env
    })
    assert.ifError(linted.error)
    assert.equal(linted.status, 0, transcript(linted))

    writeAppManifest(false)
    const unbound = spawnSync(cargo, ['check', '--quiet'], { cwd: app, encoding: 'utf8', env: process.env })
    assert.ifError(unbound.error)
    assert.notEqual(unbound.status, 0,
      'the observer no longer proves that explicit package selectors control the validated Rust keys')
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true })
  }
})

test('recursive generic constraints compile without support metadata', () => {
  const result = compilePositiveFixture('support_crate_recursive_generic_no_metadata')
  assert.ifError(result.error)
  assert.equal(result.status, 0, transcript(result))
})

test('an incremental warm server reuses a declaration\'s support-crate request and still finds conflicts', {
  skip: process.platform !== 'darwin' || process.arch !== 'arm64'
}, async () => {
  // Step 9b-5 of docs/incremental-generation.md: the after-typing capture of a class that Haxe did not
  // type again is saved between requests. The fixture is metal with `rust_no_hxrt`, so the saved capture
  // of `SampleApi` holds its support-crate request and its runtime operations.
  const port = await unusedLoopbackPort()
  const fixtureRoot = path.join(repoRoot, 'test', 'contract', 'support_crate_incremental_reuse')
  const cacheRoot = path.join(repoRoot, '.cache')
  fs.mkdirSync(cacheRoot, { recursive: true })
  const scratch = fs.mkdtempSync(path.join(cacheRoot, 'hxrs-support-reuse-'))
  fs.cpSync(fixtureRoot, scratch, { recursive: true })
  const output = path.join(scratch, 'out')
  const mainFile = path.join(scratch, 'reuse', 'Main.hx')
  const mainText = fs.readFileSync(mainFile, 'utf8')
  const log = 'incremental_log.txt'
  const unit = 'after-typing:class:reuse.SampleApi|reuse.SampleApi'
  // An ordinary class with a body that no step edits: its saved capture holds its runtime operations.
  const helperUnit = 'after-typing:class:reuse.Helper|reuse.Helper'
  const compilerServer = spawn(haxeServer, ['--wait', String(port)], {
    cwd: repoRoot,
    stdio: ['ignore', 'pipe', 'pipe'],
    env: process.env
  })
  const compile = (...defines) => spawnSync(haxe, [
    '--connect', String(port),
    'compile.hxml',
    '-D', 'reflaxe_rust_incremental',
    '-D', 'reflaxe_rust_incremental_log',
    ...defines.flatMap(define => ['-D', define])
  ], {
    cwd: scratch,
    encoding: 'utf8',
    env: process.env
  })
  const verdict = (name = unit) => {
    const line = fs.readFileSync(path.join(output, log), 'utf8').split('\n').find(entry => entry.startsWith(`${name}\t`))
    return line === undefined ? '(no line)' : line.slice(name.length + 1)
  }
  const tree = () => snapshotTree(output, true).filter(entry => entry.path !== log)
  let edits = 0
  let editClock = Math.floor(Date.now() / 1000)
  // Each edit moves the modification time forward, so the server sees it even within the same second.
  const editMain = (text) => {
    fs.writeFileSync(mainFile, `${text}\n// edit ${++edits}\n`)
    editClock += 10
    fs.utimesSync(mainFile, editClock, editClock)
  }
  const succeeds = (label, defines, expected) => {
    const result = compile(...defines)
    assert.ifError(result.error)
    assert.equal(result.status, 0, `${label}: ${transcript(result)}`)
    assert.equal(verdict(), expected, `${label}: the verdict of ${unit}`)
    assert.equal(verdict(helperUnit), expected, `${label}: the verdict of ${helperUnit}`)
  }

  try {
    await waitForCompilerServer(port, compilerServer)

    succeeds('the first request', [], 'no entry')
    assert.equal(fs.existsSync(path.join(output, 'support-crates', 'sample_support', 'src', 'lib.rs')), true)
    const firstTree = tree()

    // An edit of Main types Main again but not SampleApi, whose saved capture is used.
    editMain(mainText)
    succeeds('an edit of Main', [], 'reused')
    assert.deepEqual(tree(), firstTree, 'the request that reused the saved capture changed the output tree')

    // Main starts using a second declaration of the same crate with another source root. The saved
    // request of SampleApi is merged with the new one, so the conflict is still found.
    editMain(mainText.replace('SampleApi.answer() * 2', 'SampleApi.answer() + Conflict.answer()'))
    const conflict = compile()
    assert.ifError(conflict.error)
    assert.notEqual(conflict.status, 0, 'the conflicting declaration unexpectedly compiled')
    assert.match(transcript(conflict), /Conflicting `@:rustSupportCrate` declaration for crate `sample_support`/)
    assert.deepEqual(tree(), firstTree, 'the failed request changed the output tree')

    editMain(mainText)
    succeeds('Main without the conflict', [], 'reused')
    assert.deepEqual(tree(), firstTree, 'the request after the conflict changed the output tree')

    // The check runs the capture again and stops with an internal error if it differs from the saved one.
    // A new define set starts a new macro context, so its first request fills the cache again.
    succeeds('the first checked request', ['reflaxe_rust_incremental_check'], 'no entry')
    editMain(mainText)
    succeeds('a checked edit of Main', ['reflaxe_rust_incremental_check'], 'reusable')
    assert.deepEqual(tree(), firstTree, 'a checked request changed the output tree')
  } finally {
    compilerServer.kill('SIGTERM')
    await new Promise(resolve => {
      if (compilerServer.exitCode !== null) return resolve()
      compilerServer.once('exit', resolve)
      setTimeout(() => {
        compilerServer.kill('SIGKILL')
        resolve()
      }, 2000).unref()
    })
    fs.rmSync(scratch, { recursive: true, force: true })
  }
})
