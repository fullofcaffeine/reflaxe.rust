#!/usr/bin/env node

const assert = require('assert')
const crypto = require('crypto')
const childProcess = require('child_process')
const fs = require('fs')
const os = require('os')
const path = require('path')

const root = path.resolve(__dirname, '..', '..')
const harnessPath = path.join(root, 'scripts', 'ci', 'harness.sh')
const verifierPath = path.join(root, 'scripts', 'ci', 'verify-required-rust-tests.sh')
const exampleDir = path.join(root, 'examples', 'profile_storyboard')
const requiredTestsPath = path.join(exampleDir, 'required-rust-tests.txt')
const weeklyPath = path.join(root, '.github', 'workflows', 'weekly-ci-evidence.yml')
const portableSysScript = path.join(root, 'scripts', 'ci', 'check-portable-sys-failures.py')
const portableSysFixture = path.join(root, 'test', 'runtime_e2e', 'portable_sys_failures', 'Main.hx')
const portableSysRuntime = path.join(root, 'runtime', 'hxrt', 'src', 'sys.rs')
const portableSysAdapter = path.join(root, 'std', 'rust', '_std', 'Sys.hx')
const portableSysReviewedLock = path.join(root, 'test', 'compatibility-baselines', 'fresh-cargo-resolution', 'portable', 'Cargo.lock')
const reviewedResolutionManifest = path.join(root, 'test', 'compatibility-baselines', 'fresh-cargo-resolution', 'manifest.json')
const lockReentrancyScript = path.join(root, 'scripts', 'ci', 'check-native-lock-reentrancy.py')
const lockReentrancyFixture = path.join(root, 'test', 'runtime_e2e', 'native_lock_reentrancy', 'Main.hx')
const threadLifecycleScript = path.join(root, 'scripts', 'ci', 'check-thread-event-loop-lifecycle.py')
const threadLifecycleFixture = path.join(root, 'test', 'runtime_e2e', 'thread_event_loop_lifecycle', 'Main.hx')
const semanticDiffRunner = path.join(root, 'test', 'run-semantic-diff.py')
const pythonToolCommands = path.join(root, 'scripts', 'ci', 'python_tool_commands.py')
const windowsSmokePath = path.join(root, 'scripts', 'ci', 'windows-smoke.sh')
const portableSysRunnerSha256 = '5368405639b358d76f46589c432971572cffbee72986285fe03eaf5eb9a2de7a'
const portableSysFixtureSha256 = 'b42e9b66aedde4b4943ed9cd5519b28942e39ef9d2c9dd58b78927440512987e'
const portableSysRuntimeSha256 = '5968cc5516e315a35c738c3dda2dd065926dfc0758b9802a5c6107223ed53150'
const portableSysAdapterSha256 = '5e473605bc315be6d9af3273e327486c6bc61a4901fee8798d3fe12be106cd90'
const portableSysGeneratedEnvelopeSha256 = 'ad2630ef243554d5ebbf9159725a90dab33f72859571fb8907d9556891d727b2'

const requireMatch = (text, pattern, message) => {
  assert(pattern.test(text), message)
}

const replaceUnique = (source, target, replacement, message) => {
  const start = source.indexOf(target)
  assert.notStrictEqual(start, -1, message)
  assert.strictEqual(source.indexOf(target, start + target.length), -1, message)
  const result = source.slice(0, start) + replacement + source.slice(start + target.length)
  assert.notStrictEqual(result, source, message)
  return result
}

const sourceSha256 = source => crypto.createHash('sha256').update(source).digest('hex')

const pythonFunctionSource = (source, name, message) => {
  const lines = source.split('\n')
  const starts = lines
    .map((line, index) => line.startsWith(`def ${name}(`) ? index : -1)
    .filter(index => index >= 0)
  assert.strictEqual(starts.length, 1, message)
  const start = starts[0]
  let end = start + 1
  while (end < lines.length && !lines[end - 1].trimEnd().endsWith(':')) end += 1
  while (end < lines.length && (lines[end].trim() === '' || /^\s/.test(lines[end]))) end += 1
  return lines.slice(start, end).join('\n').trimEnd()
}

const requireExactFunctionHashes = (source, extractor, expected, message) => {
  for (const [name, expectedHash] of Object.entries(expected)) {
    assert.strictEqual(sourceSha256(extractor(source, name, message)), expectedHash, message)
  }
}

const maskHaxeTrivia = source => {
  const masked = source.split('')
  let state = 'code'
  let quote = ''
  let blockDepth = 0
  const hide = index => {
    if (source[index] !== '\n' && source[index] !== '\r') masked[index] = ' '
  }
  for (let index = 0; index < source.length; index += 1) {
    const current = source[index]
    const next = source[index + 1]
    if (state === 'code') {
      if (current === '<') {
        assert.fail('portable stream evidence fixture must not use Haxe inline markup')
      } else if (current === '~' && next === '/') {
        assert.fail('portable stream evidence fixture must not use Haxe EReg literals')
      } else if (current === '/' && next === '/') {
        hide(index)
        hide(index + 1)
        index += 1
        state = 'line-comment'
      } else if (current === '/' && next === '*') {
        hide(index)
        hide(index + 1)
        index += 1
        blockDepth = 1
        state = 'block-comment'
      } else if (current === '"' || current === "'") {
        hide(index)
        quote = current
        state = 'string'
      }
    } else if (state === 'line-comment') {
      hide(index)
      if (current === '\n' || current === '\r') state = 'code'
    } else if (state === 'block-comment') {
      hide(index)
      if (current === '/' && next === '*') {
        hide(index + 1)
        index += 1
        blockDepth += 1
      } else if (current === '*' && next === '/') {
        hide(index + 1)
        index += 1
        blockDepth -= 1
        if (blockDepth === 0) state = 'code'
      }
    } else {
      hide(index)
      if (quote === "'" && current === '$' && next === '{') {
        assert.fail('portable stream evidence fixture must not use Haxe string interpolation')
      } else if (current === '\\') {
        hide(index + 1)
        index += 1
      } else if (current === quote) {
        state = 'code'
      }
    }
  }
  assert.strictEqual(state, 'code', 'portable stream fixture comments and strings must be terminated')
  return masked.join('')
}

const haxeMainClassSource = (source, message) => {
  const masked = maskHaxeTrivia(source)
  assert(!/#(?:if|elseif|else|end)\b/.test(masked), message)
  assert(!/\bmacro\b|@:/.test(masked), message)
  const declarations = Array.from(masked.matchAll(/\bclass\s+Main\b/g))
  assert.strictEqual(declarations.length, 1, message)
  const classStart = declarations[0].index
  assert.strictEqual(
    source.slice(0, classStart),
    'import haxe.io.Eof;\nimport haxe.io.Error;\nimport haxe.io.Bytes;\n\n',
    message
  )
  const bodyStart = masked.indexOf('{', classStart + declarations[0][0].length)
  assert.notStrictEqual(bodyStart, -1, message)
  assert(/^class\s+Main\s*\{$/.test(masked.slice(classStart, bodyStart + 1)), message)
  let depth = 0
  for (let index = bodyStart; index < masked.length; index += 1) {
    if (masked[index] === '{') depth += 1
    if (masked[index] === '}') depth -= 1
    if (depth === 0) {
      assert.strictEqual(source.slice(index + 1), '\n', message)
      return source.slice(classStart, index + 1)
    }
  }
  assert.fail(message)
}

const haxeFunctionSource = (source, name, message) => {
  const masked = maskHaxeTrivia(source)
  assert(!/#(?:if|elseif|else|end)\b/.test(masked), message)
  const declaration = new RegExp(`\\bfunction\\s+${name}\\s*\\(`, 'g')
  const declarations = Array.from(masked.matchAll(declaration)).filter(match => {
    let depth = 0
    for (let index = 0; index < match.index; index += 1) {
      if (masked[index] === '{') depth += 1
      if (masked[index] === '}') depth -= 1
    }
    return depth === 1
  })
  assert.strictEqual(declarations.length, 1, message)
  const functionStart = declarations[0].index
  let start = Math.max(masked.lastIndexOf('\n', functionStart), masked.lastIndexOf('\r', functionStart)) + 1
  while (start < functionStart && /\s/.test(masked[start])) start += 1
  const bodyStart = masked.indexOf('{', functionStart + declarations[0][0].length)
  assert.notStrictEqual(bodyStart, -1, message)
  let depth = 0
  for (let index = bodyStart; index < masked.length; index += 1) {
    if (masked[index] === '{') depth += 1
    if (masked[index] === '}') depth -= 1
    if (depth === 0) return source.slice(start, index + 1)
  }
  assert.fail(message)
}

const replaceHaxeFunction = (source, name, replacement, message) => {
  const mainClass = haxeMainClassSource(source, message)
  return replaceUnique(source, haxeFunctionSource(mainClass, name, message), replacement, message)
}

const assertPortableSysModuleEnvelopes = (contract, fixtureSource, runtimeSource) => {
  const message = 'portable Sys evidence must bind the complete runner, fixture, and runtime modules'
  assert.strictEqual(sourceSha256(contract), portableSysRunnerSha256, message)
  assert.strictEqual(sourceSha256(fixtureSource), portableSysFixtureSha256, message)
  assert.strictEqual(sourceSha256(runtimeSource), portableSysRuntimeSha256, message)
  const declaredFixtureHash = contract.match(/EXPECTED_MAIN_SHA256\s*=\s*["']([0-9a-f]{64})["']/)
  const declaredRuntimeHash = contract.match(/EXPECTED_SYS_RS_SHA256\s*=\s*["']([0-9a-f]{64})["']/)
  assert(declaredFixtureHash, message)
  assert(declaredRuntimeHash, message)
  assert.strictEqual(declaredFixtureHash[1], portableSysFixtureSha256, message)
  assert.strictEqual(declaredRuntimeHash[1], portableSysRuntimeSha256, message)
}

const assertPortableSysGeneratedEnvelope = (contract, adapterSource, reviewedLockSource, reviewedManifest) => {
  const message = 'portable Sys evidence must bind the adapter and complete generated executable tree'
  assert.strictEqual(sourceSha256(adapterSource), portableSysAdapterSha256, message)
  const portableCases = reviewedManifest.cases.filter(entry => entry.id === 'portable')
  assert.strictEqual(portableCases.length, 1, message)
  assert.strictEqual(sourceSha256(reviewedLockSource), portableCases[0].lockSha256, message)
  const declaredAdapterHash = contract.match(/EXPECTED_SYS_HX_SHA256\s*=\s*["']([0-9a-f]{64})["']/)
  const declaredGeneratedHash = contract.match(/EXPECTED_GENERATED_ENVELOPE_SHA256\s*=\s*["']([0-9a-f]{64})["']/)
  assert(declaredAdapterHash, message)
  assert(declaredGeneratedHash, message)
  assert.strictEqual(declaredAdapterHash[1], portableSysAdapterSha256, message)
  assert.strictEqual(declaredGeneratedHash[1], portableSysGeneratedEnvelopeSha256, message)
  assert(!contract.includes('EXPECTED_REVIEWED_LOCK_SHA256'), message)
  requireMatch(contract, /def reviewed_lock_sha256\(\) -> str:/, message)
  requireMatch(contract, /fresh-cargo-resolution["']\s*\/\s*["']manifest\.json/, message)
  requireMatch(contract, /entry\.get\(["']id["']\)\s*==\s*["']portable["']/, message)
  requireMatch(contract, /portable_cases\[0\]\.get\(["']lockSha256["']\)/, message)
  requireMatch(contract, /def canonical_generated_envelope_sha256\(generated: Path\) -> str:/, message)
  requireMatch(contract, /entry\.is_symlink\(\)[\s\S]*raise AssertionError/, message)
  requireMatch(contract, /relative\.as_posix\(\)\.encode\(["']utf-8["']\)/, message)
  requireMatch(contract, /len\(path_bytes\)\.to_bytes\(8, ["']big["']\)/, message)
  requireMatch(contract, /len\(contents\)\.to_bytes\(8, ["']big["']\)/, message)
  requireMatch(contract, /reviewed_lock_bytes[\s\S]*generated \/ ["']Cargo\.lock["'][\s\S]*write_bytes\(generated_lock_bytes\)/, message)
  requireMatch(contract, /assert_generated_executable_origin\(generated\)[\s\S]*cargo["'], ["']build["'], ["']-q["'], ["']--locked["'][\s\S]*assert_generated_executable_origin\(generated\)[\s\S]*observer_controls = subprocess\.run/, message)
}

const assertPortableSysCargoIsolation = contract => {
  const message = 'portable Sys evidence must isolate Cargo configuration and resolved dependency sources'
  requireMatch(contract, /--assert-cargo-environment-isolation/, message)
  requireMatch(contract, /--assert-cargo-physical-ancestry/, message)
  requireMatch(contract, /def canonical_temporary_root\(temporary: str\) -> Path:/, message)
  requireMatch(contract, /def isolated_cargo_environment\(/, message)
  requireMatch(contract, /def assert_no_ambient_cargo_config\(/, message)
  requireMatch(contract, /metadata\[["']workspace_root["']\][\s\S]*generated\.resolve\(\)/, message)
  requireMatch(contract, /expected_lock_packages[\s\S]*actual_metadata_packages/, message)
  requireMatch(contract, /cargo_home \/ ["']registry["'] \/ ["']src["']/, message)

  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'reflaxe-rust-hostile-cargo-home-'))
  try {
    const cargoHome = path.join(temporary, 'cargo-home')
    fs.mkdirSync(cargoHome)
    fs.writeFileSync(
      path.join(cargoHome, 'config.toml'),
      'paths = ["/tmp/forged-lock_api-0.4.14"]\n',
      'utf8'
    )
    const completed = childProcess.spawnSync(
      'python3',
      [portableSysScript, '--assert-cargo-environment-isolation'],
      {
        cwd: root,
        env: {
          ...process.env,
          CARGO_HOME: cargoHome,
          CARGO_SOURCE_CRATES_IO_REPLACE_WITH: 'forged',
          CARGO_SOURCE_FORGED_DIRECTORY: '/tmp/forged-registry',
          RUSTFLAGS: '--cfg forged_evidence',
        },
        encoding: 'utf8',
      }
    )
    assert.strictEqual(completed.status, 0, `${message}\n${completed.stdout}\n${completed.stderr}`)
    assert.strictEqual(completed.stdout, '[portable-sys-failures] Cargo environment isolated\n', message)
    assert.strictEqual(completed.stderr, '', message)
  } finally {
    fs.rmSync(temporary, { recursive: true, force: true })
  }

  const symlinkRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'reflaxe-rust-symlinked-cargo-root-'))
  try {
    const physicalParent = path.join(symlinkRoot, 'physical-parent')
    const physicalTemporary = path.join(physicalParent, 'temporary')
    const cargoConfig = path.join(physicalParent, '.cargo')
    const logicalTemporary = path.join(symlinkRoot, 'logical-temporary')
    fs.mkdirSync(physicalTemporary, { recursive: true })
    fs.mkdirSync(cargoConfig)
    fs.writeFileSync(
      path.join(cargoConfig, 'config.toml'),
      '[build]\nrustc-wrapper = "/definitely/missing/forge-rustc"\n',
      'utf8'
    )
    fs.symlinkSync(physicalTemporary, logicalTemporary, 'dir')
    const completed = childProcess.spawnSync(
      'python3',
      [portableSysScript, '--assert-cargo-physical-ancestry'],
      {
        cwd: root,
        env: {...process.env, TMPDIR: logicalTemporary},
        encoding: 'utf8',
      }
    )
    assert.strictEqual(completed.status, 0, `${message}\n${completed.stdout}\n${completed.stderr}`)
    assert.strictEqual(completed.stdout, '[portable-sys-failures] physical Cargo ancestry rejected\n', message)
    assert.strictEqual(completed.stderr, '', message)
  } finally {
    fs.rmSync(symlinkRoot, { recursive: true, force: true })
  }
}

const assertPortableSysHermeticSource = (contract, fixtureSource) => {
  const message = 'portable Sys runner must compile only the complete validated Main.hx module'
  requireMatch(
    contract,
    /pinned Haxe, Lix, and reflaxe\.rust compiler macros are trusted evidence-harness inputs/,
    'portable Sys evidence must state its compiler-toolchain trust boundary'
  )
  const expectedHash = contract.match(/EXPECTED_MAIN_SHA256\s*=\s*["']([0-9a-f]{64})["']/)
  assert(expectedHash, message)
  assert.strictEqual(
    expectedHash[1],
    crypto.createHash('sha256').update(fixtureSource).digest('hex'),
    message
  )
  requireMatch(contract, /fixture_entries\s*=\s*\{path\.name for path in FIXTURE\.iterdir\(\)\}/, message)
  requireMatch(contract, /expected_entries\s*=\s*\{"Main\.hx", "compile\.hxml"\}/, message)
  requireMatch(contract, /if fixture_entries != expected_entries:[\s\S]*raise AssertionError/, message)
  requireMatch(contract, /hashlib\.sha256\(fixture_bytes\)\.hexdigest\(\)/, message)
  requireMatch(contract, /isolated_path\.write_bytes\(fixture_bytes\)/, message)
  requireMatch(contract, /fixture_source\s*=\s*prepare_fixture_source\(temp_root\)/, message)
  requireMatch(
    contract,
    /["']-lib["'],\s*["']reflaxe\.rust["'][\s\S]*["']-cp["'],\s*str\(fixture_source\),\s*["']-main["'],\s*["']Main["']/,
    message
  )
  requireMatch(contract, /["']-v["'][\s\S]*assert_compiler_source_origins\(haxe_result, fixture_source \/ ["']Main\.hx["']\)/, message)
  requireMatch(contract, /main_sources\s*=\s*\[path for path in parsed_sources if path\.name == ["']Main\.hx["']\]/, message)
  requireMatch(contract, /expected_sys\s*=\s*\(ROOT \/ ["']std["'] \/ ["']rust["'] \/ ["']_std["'] \/ ["']Sys\.hx["']\)\.resolve\(\)/, message)
  assert(!/import\.hx|ForgedSys\.hx/.test(contract), message)
  requireExactFunctionHashes(contract, pythonFunctionSource, {
    project_haxe_command: 'afeb22861bff19e1cda067132b445bb50509e37d85ff7081e22f9a14a0f7894a',
    run_checked: 'b4092eeb8f1b64398c783f09da94556faf4e9cbe6e1a3f4ee4e9912653a61616',
    run_with_closed_pipe: '52774e7e600126036fdafa48a87a9b169bddc2e54806e561a1ac1406cf23287f',
    prepare_fixture_source: '0f47204ad76b90011626267a338cccf656553d06fd62889546479088107783df',
    assert_compiler_source_origins: '0d46ab0a19bd7e7ecab31b95cb260c1934d0cf2cc8e0bad71a9f6d0a0373f0a3',
    prepare_reviewed_lock: '8b14f67abde1b307e9df274fddbf042f7a993cc16ccaf2f3b2a9035668a31b7c',
    canonical_generated_envelope_sha256: '99f5b78cbb95ba8fe0485cf36b6c8597df657f3dd3ebe25722e042407ae19652',
    assert_generated_executable_origin: '1e24a1c02646bb0cc1d9cb8b6446d1ea2e279f672a0905a02ab3715932c7348c',
    canonical_temporary_root: 'cdc22199a3ce348300a40e5feb70d55d870263e4c11bac1ac4ee3a97ba968fd2',
    isolated_cargo_environment: '1883d10058d92426051c81166682bff0ba53ff28b8a3bf21a372a4550e2d520c',
    assert_no_ambient_cargo_config: '3b9d1bd4470ecaa049e78c052d8502400b6b725722a97c97937a948fb4e6fea6',
    expected_lock_packages: 'e8630b75bfff98d1dd4beb92443ebeb1c3bed574833dafb18c6d5e9ceff17b75',
    assert_runtime_and_cargo_origin: '4e4252e2a08fd5b76f5496077b9d408ec0485f7fc4729a467a3a842a37fd2996',
    assert_cargo_environment_isolation: '4fdab0d9eb9e8e9ce026c67ef5dfeba995ea2bfd4cb6cf89793b74c28f7da066',
    assert_cargo_physical_ancestry: '4f1d3fd355040c7fe680c18d433f13bcf3a469c45525b1f03cf5d981692dad39',
    main: '69a059799b5d11750587d239c36693476bd30f9e2e3906ab3fbb55cd646f070a',
  }, message)
}

const assertPortableSysProcessOutputs = contract => {
  const message = 'portable Sys process evidence must compare stdout and stderr exactly'
  requireMatch(
    contract,
    /def assert_process\([\s\S]*expected_stdout:\s*str,[\s\S]*expected_stderr:\s*str,[\s\S]*\)\s*->\s*None:/,
    message
  )
  requireMatch(contract, /actual_stdout\s*=\s*completed\.stdout\.decode\([\s\S]*if actual_stdout != expected_stdout:/, message)
  requireMatch(contract, /actual_stderr\s*=\s*completed\.stderr\.decode\([\s\S]*if actual_stderr != expected_stderr:/, message)
  requireExactFunctionHashes(contract, pythonFunctionSource, {
    assert_process: '566d65432d992902db2bf5ca484298062e19d952df57b35441aff71827de058e',
  }, message)
}

const assertPortableIoClassification = source => {
  const message = 'portable stream evidence must accept only Error.Custom and route both Error catches through its classifier'
  const mainClass = haxeMainClassSource(source, message)
  const classifier = haxeFunctionSource(mainClass, 'classifyIo', message)
  requireMatch(
    classifier,
    /^static function classifyIo\(error:Error\):String\s*\{\s*return switch \(error\)\s*\{\s*case Custom\(_\):\s*["']io_custom["'];\s*case _:\s*["']wrong_io_error["'];\s*\}\s*\}$/,
    message
  )
  const catchIo = haxeFunctionSource(mainClass, 'catchIo', message)
  requireMatch(
    catchIo,
    /^static function catchIo\(operation:Void->Void\):String\s*\{\s*try\s*\{\s*operation\(\);\s*return ["']not_caught["'];\s*\}\s*catch \(error:Error\)\s*\{\s*return classifyIo\(error\);\s*\}\s*catch \(_:Dynamic\)\s*\{\s*return ["']wrong_error["'];\s*\}\s*\}$/,
    message
  )
  const stdinRead = haxeFunctionSource(mainClass, 'stdinRead', message)
  requireMatch(
    stdinRead,
    /^static function stdinRead\(label:String\):Void\s*\{\s*var stdin = Sys\.stdin\(\);\s*var outcome = ["']byte["'];\s*try\s*\{\s*stdin\.readByte\(\);\s*\}\s*catch \(_:Eof\)\s*\{\s*outcome = ["']eof["'];\s*\}\s*catch \(error:Error\)\s*\{\s*outcome = classifyIo\(error\);\s*\}\s*catch \(_:Dynamic\)\s*\{\s*outcome = ["']wrong_error["'];\s*\}\s*printOutcome\(Sys\.stdout\(\), label, outcome\);\s*\}$/,
    message
  )
  requireExactFunctionHashes(mainClass, haxeFunctionSource, {
    brokenStdoutWriteBytes: '624a3d43b0f86907dc5ff6d6c2144feda39806d8c8f7be7328195d8196d26d3d',
    brokenSysPrint: '557e831c30b033e31c97a8dafafe260faaea03fa0941fdc0f645e2a2f4613d4a',
    brokenStderrWriteBytes: 'bc0bfc5ac057082d4a5986034c0b783cff4fa7bf23e64613058da960df2689d0',
    invalidSetCwd: 'a815f3ac2dcf22ec3f92cc5360093c8bfb903869153b60808a2f152b3339a357',
    missingDirectCommand: '0120c5e2ef9f246a187d77b7ccdafca5b4b52f42b982b91e06095d7433db4d2d',
    invalidEnvironmentName: '25451468cdbc8d5c1cbcaa54d2f0965c781d8f2eff3163e8a369ba2197ed5902',
    stdinRead: '1c3764aa5c3170c0d0cf69853a0b220cad9e9dcae2dfc02a3103e397015de2f4',
  }, message)
  const observerControls = haxeFunctionSource(mainClass, 'observerControls', message)
  assert.strictEqual(observerControls, `static function observerControls():Void {
\t\tvar stdout = Sys.stdout();
\t\tprintOutcome(stdout, "classifier_custom", classifyIo(Error.Custom("control")));
\t\tprintOutcome(stdout, "classifier_blocked", classifyIo(Error.Blocked));
\t\tprintOutcome(stdout, "classifier_overflow", classifyIo(Error.Overflow));
\t\tprintOutcome(stdout, "classifier_outside_bounds", classifyIo(Error.OutsideBounds));
\t\tprintOutcome(stdout, "catch_no_throw", catchIo(() -> {}));
\t\tprintOutcome(stdout, "catch_custom", catchIo(() -> {
\t\t\tthrow Error.Custom("control");
\t\t}));
\t\tprintOutcome(stdout, "catch_outside_bounds", catchIo(() -> {
\t\t\tthrow Error.OutsideBounds;
\t\t}));
\t\tprintOutcome(stdout, "catch_dynamic", catchIo(() -> {
\t\t\tthrow "control";
\t\t}));
\t}`, message)
  const printOutcome = haxeFunctionSource(mainClass, 'printOutcome', message)
  assert.strictEqual(printOutcome, `static function printOutcome(out:haxe.io.Output, label:String, outcome:String):Void {
\t\tout.writeString(label + "=" + outcome + "\\n");
\t\tout.writeString(label + "_continued=true\\n");
\t\tout.flush();
\t}`, message)
  const mainFunction = haxeFunctionSource(mainClass, 'main', message)
  assert.strictEqual(mainFunction, `static function main():Void {
\t\tvar mode = Sys.args()[0];
\t\tswitch (mode) {
\t\t\tcase "observer-controls": observerControls();
\t\t\tcase "broken-stdout-write-bytes": brokenStdoutWriteBytes();
\t\t\tcase "broken-sys-print": brokenSysPrint();
\t\t\tcase "broken-stderr-write-bytes": brokenStderrWriteBytes();
\t\t\tcase "stdin-error": stdinRead("stdin_error");
\t\t\tcase "stdin-eof": stdinRead("stdin_eof");
\t\t\tcase "cpu-time": cpuTimeDisposition();
\t\t\tcase "missing-command": missingDirectCommand(Sys.args()[1]);
\t\t\tcase "invalid-env": invalidEnvironmentName();
\t\t\tcase "invalid-set-cwd": invalidSetCwd(Sys.args()[1]);
\t\t\tcase _: throw "unknown portable Sys failure-contract mode: " + mode;
\t\t}
\t}`, message)
}

const main = () => {
  assert(fs.existsSync(requiredTestsPath), 'profile_storyboard must declare its required generated Rust tests')

  const requiredTests = fs.readFileSync(requiredTestsPath, 'utf8')
    .split(/\r?\n/)
    .map(line => line.trim())
    .filter(line => line.length > 0 && !line.startsWith('#'))

  assert(requiredTests.length >= 2, 'the profile runtime contract must require multiple meaningful tests')
  assert(new Set(requiredTests).size === requiredTests.length, 'required generated Rust test names must be unique')
  for (const testName of requiredTests) {
    assert(/^__hx_tests::[a-z0-9_]+$/.test(testName), `invalid generated Rust test name: ${testName}`)
  }

  for (const hxml of ['compile.portable.ci.hxml', 'compile.metal.ci.hxml']) {
    assert(fs.existsSync(path.join(exampleDir, hxml)), `profile runtime contract requires ${hxml}`)
  }

  const harness = fs.readFileSync(harnessPath, 'utf8')
  requireMatch(
    harness,
    /verify-required-rust-tests\.sh/,
    'the compiler harness must enforce required generated Rust test inventories'
  )
  assert(fs.existsSync(verifierPath), 'the generated Rust test inventory verifier must exist')

  assert(fs.existsSync(lockReentrancyScript), 'the native lock reentrancy subprocess harness must exist')
  assert(fs.existsSync(lockReentrancyFixture), 'the native lock reentrancy Haxe fixture must exist')
  assert(fs.existsSync(pythonToolCommands), 'Python E2E harnesses require a cross-platform project-tool launcher')
  requireMatch(
    harness,
    /test:native-lock-reentrancy/,
    'the full compiler harness must execute the native lock reentrancy contract'
  )
  assert(fs.existsSync(threadLifecycleScript), 'the thread/EventLoop lifecycle subprocess harness must exist')
  assert(fs.existsSync(threadLifecycleFixture), 'the thread/EventLoop lifecycle Haxe fixture must exist')
  requireMatch(
    harness,
    /test:thread-event-loop-lifecycle/,
    'the full compiler harness must execute the thread/EventLoop lifecycle contract'
  )
  const lockContract = fs.readFileSync(lockReentrancyScript, 'utf8')
  const portableSysContract = fs.readFileSync(portableSysScript, 'utf8')
  const portableSysFixtureSource = fs.readFileSync(portableSysFixture, 'utf8')
  const portableSysRuntimeSource = fs.readFileSync(portableSysRuntime, 'utf8')
  const portableSysAdapterSource = fs.readFileSync(portableSysAdapter, 'utf8')
  const portableSysReviewedLockSource = fs.readFileSync(portableSysReviewedLock, 'utf8')
  const reviewedResolutionManifestSource = JSON.parse(fs.readFileSync(reviewedResolutionManifest, 'utf8'))
  requireMatch(lockContract, /TIMEOUT_SECONDS\s*=\s*5/, 'native lock reentrancy cases require a hard process timeout')
  requireMatch(lockContract, /HXRT-LOCK-REENTRANCY/, 'native lock reentrancy must assert the stable runtime error identifier')
  const threadLifecycleContract = fs.readFileSync(threadLifecycleScript, 'utf8')
  requireMatch(
    threadLifecycleContract,
    /TIMEOUT_SECONDS\s*=\s*8/,
    'thread/EventLoop lifecycle cases require a hard process timeout'
  )
  requireMatch(
    threadLifecycleContract,
    /HXRT-THREAD-NOT-ALIVE/,
    'dead-thread sends must assert the stable runtime error identifier'
  )
  requireMatch(
    threadLifecycleContract,
    /HXRT-EVENTLOOP-PROMISE-UNDERFLOW/,
    'unmatched runPromised must assert the stable runtime error identifier'
  )
  requireMatch(
    threadLifecycleContract,
    /project_haxe_command/,
    'thread/EventLoop Windows Python must launch the project Haxe shim through the shared tool contract'
  )
  requireMatch(
    lockContract,
    /project_haxe_command/,
    'native Windows Python must launch the project Haxe shim through the shared tool contract'
  )
  requireMatch(
    portableSysContract,
    /project_haxe_command/,
    'portable Sys Python must share the cross-platform project Haxe launcher'
  )
  requireMatch(
    portableSysContract,
    /os\.name\s*!=\s*["']posix["'][\s\S]*raise AssertionError/,
    'portable Sys operation evidence must fail instead of succeeding after a non-POSIX skip'
  )
  assertPortableSysHermeticSource(portableSysContract, portableSysFixtureSource)
  assertPortableSysModuleEnvelopes(portableSysContract, portableSysFixtureSource, portableSysRuntimeSource)
  assertPortableSysGeneratedEnvelope(
    portableSysContract,
    portableSysAdapterSource,
    portableSysReviewedLockSource,
    reviewedResolutionManifestSource
  )
  assertPortableSysCargoIsolation(portableSysContract)
  assertPortableSysProcessOutputs(portableSysContract)
  requireMatch(
    portableSysFixtureSource,
    /Sys\.setCwd\([\s\S]*set_cwd_unchanged/,
    'portable Sys evidence must directly exercise failed setCwd and verify cwd is unchanged'
  )
  requireMatch(
    portableSysFixtureSource,
    /stdout\.writeBytes/,
    'portable Sys evidence must directly exercise stdout writeBytes'
  )
  requireMatch(
    portableSysFixtureSource,
    /stderr\.writeBytes/,
    'portable Sys evidence must directly exercise stderr writeBytes'
  )
  const threadLifecycleFixtureSource = fs.readFileSync(threadLifecycleFixture, 'utf8')
  requireMatch(
    threadLifecycleFixtureSource,
    /loop\.loop\(\)[\s\S]*public_loop_returned/,
    'thread lifecycle evidence must directly invoke the public EventLoop.loop operation'
  )
  const semanticDiffContract = fs.readFileSync(semanticDiffRunner, 'utf8')
  requireMatch(
    semanticDiffContract,
    /from python_tool_commands import project_haxe_command/,
    'semantic diff evidence must reuse the cross-platform repository Haxe command authority'
  )
  for (const builder of ['build_interp_cmd', 'build_rust_cmd']) {
    requireMatch(
      pythonFunctionSource(semanticDiffContract, builder, `semantic diff evidence must own ${builder}`),
      /project_haxe_command\(ROOT,/,
      `${builder} must execute the selected repository Haxe toolchain`
    )
  }
  requireMatch(
    semanticDiffContract,
    /sys_getenv_null[\s\S]*unset_env/,
    'strict sys_getenv_null evidence must remove the supposedly missing key from child environments'
  )
  requireMatch(
    semanticDiffContract,
    /sys_getenv_null[\s\S]*reference_stdout\s*!=\s*["']missing\\n["']/,
    'strict sys_getenv_null evidence must assert a branch-distinguishing missing-value marker'
  )
  requireMatch(
    portableSysFixtureSource,
    /var stdout = Sys\.stdout\(\);[\s\S]*catchIo\(\(\) ->[\s\S]*stdout\.writeBytes/,
    'stdout receiver and arguments must be prepared before the one credited caught call'
  )
  requireMatch(
    portableSysFixtureSource,
    /missingDirectCommand\(path:String\)[\s\S]*Sys\.command\(path/,
    'missing-command evidence must receive a guaranteed-missing path from the checker'
  )
  const mutationMessage = 'portable stream source mutations must change one unique operative fixture fragment'
  const unicodeCommentFixture = replaceUnique(
    portableSysFixtureSource,
    'class Main {',
    'class Main {\n\t// UTF-16 offset check: 😀 { }',
    mutationMessage
  )
  assertPortableIoClassification(unicodeCommentFixture)
  const broadenedClassifier = replaceUnique(
    portableSysFixtureSource,
    'case Custom(_): "io_custom";',
    'case OutsideBounds: "io_custom";\n\t\t\tcase Custom(_): "io_custom";',
    mutationMessage
  )
  const broadSharedCatch = replaceUnique(
    portableSysFixtureSource,
    'return classifyIo(error);',
    'return "io_custom";',
    mutationMessage
  )
  const broadStdinCatch = replaceUnique(
    portableSysFixtureSource,
    'outcome = classifyIo(error);',
    'outcome = "io_custom";',
    mutationMessage
  )
  assertPortableIoClassification(portableSysFixtureSource)
  const aliasedSysFixture = replaceUnique(
    portableSysFixtureSource,
    'import haxe.io.Bytes;\n',
    'import haxe.io.Bytes;\nimport ForgedSys as Sys;\n',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(aliasedSysFixture),
    /portable stream evidence/,
    'portable stream evidence must reject an explicit alias that rebinds Sys'
  )
  const importHxClosure = replaceUnique(
    portableSysContract,
    'expected_entries = {"Main.hx", "compile.hxml"}',
    'expected_entries = {"Main.hx", "compile.hxml", "import.hx"}',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysHermeticSource(importHxClosure, portableSysFixtureSource),
    /portable Sys runner/,
    'portable Sys evidence must reject a directory-level import.hx source'
  )
  const facadeSourceClosure = replaceUnique(
    portableSysContract,
    'expected_entries = {"Main.hx", "compile.hxml"}',
    'expected_entries = {"Main.hx", "compile.hxml", "ForgedSys.hx"}',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysHermeticSource(facadeSourceClosure, portableSysFixtureSource),
    /portable Sys runner/,
    'portable Sys evidence must reject an additional facade source'
  )
  const fixtureClasspathEscape = replaceUnique(
    portableSysContract,
    'str(fixture_source)',
    'str(FIXTURE)',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysHermeticSource(fixtureClasspathEscape, portableSysFixtureSource),
    /portable Sys runner/,
    'portable Sys evidence must compile the isolated source directory'
  )
  const libraryPrecedenceEscape = replaceUnique(
    replaceUnique(
      portableSysContract,
      '            "-lib",\n            "reflaxe.rust",\n',
      '            "-cp",\n            str(fixture_source),\n            "-lib",\n            "reflaxe.rust",\n',
      mutationMessage
    ),
    '            "-cp",\n            str(fixture_source),\n            "-main",\n',
    '            "-main",\n',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysHermeticSource(libraryPrecedenceEscape, portableSysFixtureSource),
    /portable Sys runner/,
    'portable Sys evidence must keep its isolated classpath after every library expansion'
  )
  const removedOriginObserver = replaceUnique(
    portableSysContract,
    '        assert_compiler_source_origins(haxe_result, fixture_source / "Main.hx")\n',
    '',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysHermeticSource(removedOriginObserver, portableSysFixtureSource),
    /portable Sys runner/,
    'portable Sys evidence must observe the compiler-selected Main and Sys source files'
  )
  const pythonGuardMutations = [
    [
      'an early fixture-source return',
      replaceUnique(
        portableSysContract,
        '    fixture_entries = {path.name for path in FIXTURE.iterdir()}',
        '    return temp_root\n    fixture_entries = {path.name for path in FIXTURE.iterdir()}',
        mutationMessage
      ),
    ],
    [
      'an early compiler-origin return',
      replaceUnique(
        portableSysContract,
        '    compiler_output = "\\n".join',
        '    return\n    compiler_output = "\\n".join',
        mutationMessage
      ),
    ],
    [
      'a successful command fabrication',
      replaceUnique(
        portableSysContract,
        '    completed = subprocess.run(command, cwd=cwd, env=env, text=True, capture_output=True)',
        '    return subprocess.CompletedProcess(command, 0, "", "")\n    completed = subprocess.run(command, cwd=cwd, env=env, text=True, capture_output=True)',
        mutationMessage
      ),
    ],
    [
      'a closed-pipe result fabrication',
      replaceUnique(
        portableSysContract,
        '    read_fd, write_fd = os.pipe()',
        '    return subprocess.CompletedProcess([], 0, b"", b"")\n    read_fd, write_fd = os.pipe()',
        mutationMessage
      ),
    ],
    [
      'a mode-result fabrication',
      replaceUnique(
        portableSysContract,
        '        observer_controls = subprocess.run(',
        '        observer_controls = subprocess.CompletedProcess([], 0, b"", b"") if True else subprocess.run(',
        mutationMessage
      ),
    ],
  ]
  for (const [label, mutation] of pythonGuardMutations) {
    assert.throws(
      () => assertPortableSysHermeticSource(mutation, portableSysFixtureSource),
      /portable Sys runner/,
      `portable Sys evidence must reject ${label}`
    )
  }
  const reboundPythonMain = replaceUnique(
    portableSysContract,
    'if __name__ == "__main__":',
    'main = lambda: 0\n\n\nif __name__ == "__main__":',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysModuleEnvelopes(reboundPythonMain, portableSysFixtureSource, portableSysRuntimeSource),
    /portable Sys evidence/,
    'portable Sys evidence must reject rebinding the checked Python entrypoint'
  )
  const reboundLauncher = replaceUnique(
    portableSysContract,
    '    return [node, str(shim), *arguments]\n\n\ndef canonical_temporary_root(',
    '    return [node, str(shim), *arguments]\n\n\nproject_haxe_command = lambda root, arguments: ["false"]\n\n\ndef canonical_temporary_root(',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysModuleEnvelopes(reboundLauncher, portableSysFixtureSource, portableSysRuntimeSource),
    /portable Sys evidence/,
    'portable Sys evidence must reject rebinding the launcher after its checked definition'
  )
  const directAdapterFailure = replaceUnique(
    portableSysAdapterSource,
    '\t\tNativeSys.setCwd(path);',
    '\t\tthrow "forced evidence failure";',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysGeneratedEnvelope(portableSysContract, directAdapterFailure, portableSysReviewedLockSource),
    /portable Sys evidence/,
    'portable Sys evidence must reject a same-path adapter throw before runtime credit'
  )
  const forgedRuntimeFailure = replaceUnique(
    portableSysRuntimeSource,
    'PortableFailure::System("Sys.setCwd").resolve(std::env::set_current_dir(path.as_ref()));',
    'PortableFailure::System("Sys.setCwd").raise("forced evidence failure");',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysModuleEnvelopes(portableSysContract, portableSysFixtureSource, forgedRuntimeFailure),
    /portable Sys evidence/,
    'portable Sys evidence must reject a direct runtime failure that bypasses set_current_dir'
  )
  const removedStdoutComparison = replaceUnique(
    portableSysContract,
    '    if actual_stdout != expected_stdout:\n',
    '    if False:\n',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysProcessOutputs(removedStdoutComparison),
    /portable Sys process evidence/,
    'portable Sys evidence must reject removal of its stdout comparison'
  )
  const removedStderrComparison = replaceUnique(
    portableSysContract,
    '    if actual_stderr != expected_stderr:\n',
    '    if False:\n',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysProcessOutputs(removedStderrComparison),
    /portable Sys process evidence/,
    'portable Sys evidence must reject removal of its stderr comparison'
  )
  const unreachableProcessComparisons = replaceUnique(
    portableSysContract,
    '        )\n    actual_stdout = completed.stdout.decode',
    '        )\n    return\n    actual_stdout = completed.stdout.decode',
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysProcessOutputs(unreachableProcessComparisons),
    /portable Sys process evidence/,
    'portable Sys evidence must reject unreachable output comparisons'
  )
  const processGuardMutations = [
    [
      'stdout expectation reassignment',
      replaceUnique(
        portableSysContract,
        '    actual_stdout = completed.stdout.decode',
        '    expected_stdout = completed.stdout.decode("utf-8")\n    actual_stdout = completed.stdout.decode',
        mutationMessage
      ),
    ],
    [
      'stderr expectation reassignment',
      replaceUnique(
        portableSysContract,
        '    actual_stderr = completed.stderr.decode',
        '    expected_stderr = completed.stderr.decode("utf-8")\n    actual_stderr = completed.stderr.decode',
        mutationMessage
      ),
    ],
    [
      'return-code bypass',
      replaceUnique(
        portableSysContract,
        ') -> None:\n    if completed.returncode != 0:',
        ') -> None:\n    if False:',
        mutationMessage
      ),
    ],
    [
      'stdout self-comparison',
      replaceUnique(
        portableSysContract,
        '    if actual_stdout != expected_stdout:',
        '    if actual_stdout != actual_stdout:',
        mutationMessage
      ),
    ],
    [
      'stderr self-comparison',
      replaceUnique(
        portableSysContract,
        '    if actual_stderr != expected_stderr:',
        '    if actual_stderr != actual_stderr:',
        mutationMessage
      ),
    ],
  ]
  for (const [label, mutation] of processGuardMutations) {
    assert.throws(
      () => assertPortableSysProcessOutputs(mutation),
      /portable Sys process evidence/,
      `portable Sys evidence must reject ${label}`
    )
  }
  const hardCodedCreditedCalls = [
    [
      'stdout writeBytes',
      'brokenStdoutWriteBytes',
      `static function brokenStdoutWriteBytes():Void {
\t\tprintOutcome(Sys.stderr(), "broken_stdout_write_bytes", "io_custom");
\t}`,
    ],
    [
      'Sys.print',
      'brokenSysPrint',
      `static function brokenSysPrint():Void {
\t\tprintOutcome(Sys.stderr(), "broken_sys_print", "io_custom");
\t}`,
    ],
    [
      'stderr writeBytes',
      'brokenStderrWriteBytes',
      `static function brokenStderrWriteBytes():Void {
\t\tprintOutcome(Sys.stdout(), "broken_stderr_write_bytes", "io_custom");
\t}`,
    ],
    [
      'Sys.setCwd',
      'invalidSetCwd',
      `static function invalidSetCwd(path:String):Void {
\t\tSys.println("set_cwd=caught");
\t\tSys.println("set_cwd_unchanged=true");
\t\tSys.println("set_cwd_continued=true");
\t}`,
    ],
    [
      'Sys.command',
      'missingDirectCommand',
      `static function missingDirectCommand(path:String):Void {
\t\tprintOutcome(Sys.stdout(), "missing_direct_command", "caught");
\t}`,
    ],
    [
      'Sys.getEnv and putEnv',
      'invalidEnvironmentName',
      `static function invalidEnvironmentName():Void {
\t\tprintOutcome(Sys.stdout(), "invalid_get_env", "caught");
\t\tprintOutcome(Sys.stdout(), "invalid_put_env", "caught");
\t\tprintOutcome(Sys.stdout(), "invalid_put_env_value", "caught");
\t}`,
    ],
  ]
  for (const [label, functionName, hardCodedBody] of hardCodedCreditedCalls) {
    const mutation = replaceHaxeFunction(
      portableSysFixtureSource,
      functionName,
      hardCodedBody,
      mutationMessage
    )
    assert.throws(
      () => assertPortableIoClassification(mutation),
      /portable stream evidence/,
      `portable Sys evidence must reject a hard-coded ${label} transcript`
    )
  }
  const preCallTranscript = replaceHaxeFunction(
    portableSysFixtureSource,
    'closedPipePayload',
    `static function closedPipePayload():String {
\t\tvar mode = Sys.args()[0];
\t\tif (mode == "broken-stderr-write-bytes") {
\t\t\tprintOutcome(Sys.stdout(), "broken_stderr_write_bytes", "io_custom");
\t\t} else {
\t\t\tprintOutcome(Sys.stderr(), mode == "broken-sys-print" ? "broken_sys_print" : "broken_stdout_write_bytes", "io_custom");
\t\t}
\t\tSys.exit(0);
\t\treturn "";
\t}`,
    mutationMessage
  )
  assert.throws(
    () => assertPortableSysModuleEnvelopes(portableSysContract, preCallTranscript, portableSysRuntimeSource),
    /portable Sys evidence/,
    'portable Sys evidence must reject a helper transcript that exits before credited stream calls'
  )
  assert.throws(
    () => assertPortableIoClassification(broadenedClassifier),
    /portable stream evidence/,
    'portable stream evidence must reject an OutsideBounds arm that impersonates Error.Custom'
  )
  assert.throws(
    () => assertPortableIoClassification(broadSharedCatch),
    /portable stream evidence/,
    'portable stream evidence must reject a broad Error catch that returns the accepted marker directly'
  )
  assert.throws(
    () => assertPortableIoClassification(broadStdinCatch),
    /portable stream evidence/,
    'portable stream evidence must reject an invalid-stdin Error catch that assigns the accepted marker directly'
  )
  const classifierDecoy = `/*
static function classifyIo(error:Error):String {
  return switch (error) {
    case Custom(_): "io_custom";
    case _: "wrong_io_error";
  }
}
*/
`
  assert.throws(
    () => assertPortableIoClassification(classifierDecoy + broadenedClassifier),
    /portable stream evidence/,
    'portable stream evidence must reject a correct commented classifier before a broadened compiled classifier'
  )
  const commentTriviaClassifier = replaceUnique(
    broadenedClassifier,
    'static function classifyIo(',
    'static function /*gap*/ classifyIo(',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(classifierDecoy + commentTriviaClassifier),
    /portable stream evidence/,
    'portable stream evidence must reject a comment decoy before a broadened declaration with comment trivia'
  )
  const classifierStringDecoy = 'static var classifierDecoy = \'static function classifyIo(error:Error):String { return switch (error) { case Custom(_): "io_custom"; case _: "wrong_io_error"; } }\';\n'
  const stringTriviaClassifier = replaceUnique(
    broadenedClassifier,
    'static function classifyIo(',
    'static function classifyIo /*gap*/ (',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(classifierStringDecoy + stringTriviaClassifier),
    /portable stream evidence/,
    'portable stream evidence must reject a string decoy before a broadened declaration with comment trivia'
  )
  const correctClassifier = haxeFunctionSource(portableSysFixtureSource, 'classifyIo', mutationMessage)
  const modifierBroadenedClassifier = replaceUnique(
    haxeFunctionSource(broadenedClassifier, 'classifyIo', mutationMessage),
    'static function',
    'static public function',
    mutationMessage
  )
  const fieldClassifier = `static var classifyIo:Error->String = (error:Error) -> {
		return switch (error) {
			case OutsideBounds: 'io_custom';
			case Custom(_): 'io_custom';
			case _: 'wrong_io_error';
		}
	}`
  const otherClassClassifierDecoy = replaceUnique(
    portableSysFixtureSource,
    correctClassifier,
    fieldClassifier,
    mutationMessage
  ) + `

class PortableIoClassifierDecoy {
	static function classifyIo(error:Error):String {
		return switch (error) {
			case Custom(_): "io_custom";
			case _: "wrong_io_error";
		}
	}
}
`
  assert.throws(
    () => assertPortableIoClassification(otherClassClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject a classifier decoy from another top-level class'
  )
  const nestedMacroClassifierDecoy = replaceUnique(
    replaceUnique(portableSysFixtureSource, correctClassifier, fieldClassifier, mutationMessage),
    '\tstatic function main():Void {',
    `\tpublic static macro function unusedClassifierSource():haxe.macro.Expr {
\t\tvar ignored = macro class PortableIoClassifierDecoy {
\t\t\tstatic function classifyIo(error:Error):String {
\t\t\t\treturn switch (error) {
\t\t\t\t\tcase Custom(_): "io_custom";
\t\t\t\t\tcase _: "wrong_io_error";
\t\t\t\t}
\t\t\t}
\t\t};
\t\treturn macro null;
\t}

\tstatic function main():Void {`,
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(nestedMacroClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject nested macro-reified classifier decoys'
  )
  const nestedLocalClassifierDecoy = replaceUnique(
    replaceUnique(portableSysFixtureSource, correctClassifier, fieldClassifier, mutationMessage),
    '\tstatic function main():Void {',
    `\tstatic function unusedClassifierSource():Void {
\t\tfunction classifyIo(error:Error):String {
\t\t\treturn switch (error) {
\t\t\t\tcase Custom(_): "io_custom";
\t\t\t\tcase _: "wrong_io_error";
\t\t\t}
\t\t}
\t}

\tstatic function main():Void {`,
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(nestedLocalClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject nested local classifier decoys'
  )
  const buildMetadataClassifier = replaceUnique(
    portableSysFixtureSource,
    'class Main {',
    '@:build(RewriteClassifier.build())\nclass Main {',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(buildMetadataClassifier),
    /portable stream evidence/,
    'portable stream evidence must reject compiler-transforming metadata'
  )
  const inlineMarkupClassifierDecoy = replaceUnique(
    replaceUnique(portableSysFixtureSource, correctClassifier, 'static var classifyIo:Error->String = (error:Error) -> "io_custom";', mutationMessage),
    '\tstatic function main():Void {',
    `\tstatic var classifierDecoy:Dynamic = MarkupDecoy.consume(<Decoy>
static function classifyIo(error:Error):String {
\treturn switch (error) {
\t\tcase Custom(_): "io_custom";
\t\tcase _: "wrong_io_error";
\t}
}
</Decoy>);

\tstatic function main():Void {`,
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(inlineMarkupClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject inline-markup classifier decoys'
  )
  const underscoreMarkupClassifierDecoy = replaceUnique(
    replaceUnique(inlineMarkupClassifierDecoy, '<Decoy>', '<_Decoy>', mutationMessage),
    '</Decoy>',
    '</_Decoy>',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(underscoreMarkupClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject non-ASCII-letter markup-name starts'
  )
  const fragmentMarkupClassifierDecoy = replaceUnique(
    replaceUnique(inlineMarkupClassifierDecoy, '<Decoy>', '<>', mutationMessage),
    '</Decoy>',
    '</>',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(fragmentMarkupClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject empty-fragment inline markup'
  )
  const interpolatedStringFixture = replaceUnique(
    portableSysFixtureSource,
    '\t\treturn StringTools.rpad("", "x", 2048);',
    '\t\tvar interpolation = \'${"x"}\';\n\t\treturn StringTools.rpad("", interpolation, 2048);',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(interpolatedStringFixture),
    /portable stream evidence/,
    'portable stream evidence must reject single-quoted interpolation'
  )
  const forgedObserverDispatch = replaceUnique(
    portableSysFixtureSource,
    'case "observer-controls": observerControls();',
    'case "observer-controls": Sys.print("forged");',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(forgedObserverDispatch),
    /portable stream evidence/,
    'portable stream evidence must bind observer-control output to its probe method'
  )
  const forgedObserverProbe = replaceUnique(
    portableSysFixtureSource,
    'classifyIo(Error.Blocked)',
    '"wrong_io_error"',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(forgedObserverProbe),
    /portable stream evidence/,
    'portable stream evidence must reject hard-coded observer outcomes'
  )
  const forgedOutcomePrinter = replaceUnique(
    portableSysFixtureSource,
    'out.flush();',
    'Sys.stdout().flush();',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(forgedOutcomePrinter),
    /portable stream evidence/,
    'portable stream evidence must bind markers to the credited output receiver'
  )
  const inheritedBuildClassifier = replaceUnique(
    portableSysFixtureSource,
    'class Main {',
    'class Main implements TransformingMarker {',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(inheritedBuildClassifier),
    /portable stream evidence/,
    'portable stream evidence must reject inherited compiler transformations'
  )
  const crBoundaryClassifierDecoy = replaceUnique(
    otherClassClassifierDecoy,
    '\n}\n\n\nclass PortableIoClassifierDecoy {\n',
    '\n\t// scanner must stop masking at bare CR\r}class PortableIoClassifierDecoy {\n',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(crBoundaryClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must treat bare CR as a Haxe line-comment boundary'
  )
  const conditionalClassifierDecoy = replaceUnique(
    portableSysFixtureSource,
    correctClassifier,
    `#if oracle_inactive_decoy\n${correctClassifier}\n#end\n\n${modifierBroadenedClassifier}`,
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(conditionalClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject an inactive classifier decoy before a modifier-bearing compiled classifier'
  )
  const inlineConditionalOperative = replaceUnique(
    modifierBroadenedClassifier,
    'function classifyIo',
    'function #if (!oracle_inactive_decoy) classifyIo #else hiddenClassifyIo #end',
    mutationMessage
  )
  const inlineConditionalClassifierDecoy = replaceUnique(
    portableSysFixtureSource,
    correctClassifier,
    `static var inlineDirectiveAnchor = 0; #if oracle_inactive_decoy\n${correctClassifier} #else\n${inlineConditionalOperative} #end`,
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(inlineConditionalClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject inline conditional directives with one scanner-visible decoy'
  )
  const eregClassifierDecoy = replaceUnique(
    portableSysFixtureSource,
    correctClassifier,
    `static var classifierPattern = ~/${correctClassifier.replace(/\r?\n/g, ' ')}/;\n\n${modifierBroadenedClassifier}`,
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(eregClassifierDecoy),
    /portable stream evidence/,
    'portable stream evidence must reject an EReg classifier decoy before a modifier-bearing compiled classifier'
  )
  const commentedSharedCatch = replaceUnique(
    portableSysFixtureSource,
    'return classifyIo(error);',
    '/* catch (error:Error) { return classifyIo(error); } */\n\t\t\treturn "io_custom";',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(commentedSharedCatch),
    /portable stream evidence/,
    'portable stream evidence must reject a correct commented catch before a broad compiled catch'
  )
  const commentedStdinCatch = replaceUnique(
    portableSysFixtureSource,
    'outcome = classifyIo(error);',
    '/* catch (_:Eof) { outcome = "eof"; } catch (error:Error) { outcome = classifyIo(error); } */\n\t\t\toutcome = "io_custom";',
    mutationMessage
  )
  assert.throws(
    () => assertPortableIoClassification(commentedStdinCatch),
    /portable stream evidence/,
    'portable stream evidence must reject a correct commented stdin catch pair before a broad compiled catch'
  )
  const pythonTools = fs.readFileSync(pythonToolCommands, 'utf8')
  requireMatch(pythonTools, /haxeshim\.js/, 'the shared Python tool contract must own the Lix Haxe shim path')
  requireMatch(pythonTools, /\[node, str\(shim\)/, 'the Lix Haxe shim must be launched explicitly through Node')
  const windowsSmoke = fs.readFileSync(windowsSmokePath, 'utf8')
  requireMatch(
    windowsSmoke,
    /check-native-lock-reentrancy\.py/,
    'the curated Windows lane must execute the platform-independent native lock contract'
  )
  requireMatch(
    windowsSmoke,
    /check-thread-event-loop-lifecycle\.py/,
    'the curated Windows lane must execute the platform-independent thread lifecycle contract'
  )
  const verifier = fs.readFileSync(verifierPath, 'utf8')
  requireMatch(
    verifier,
    /cargo test.*--list/,
    'the compiler harness must inspect the generated Cargo test inventory before execution'
  )

  const weekly = fs.readFileSync(weeklyPath, 'utf8')
  requireMatch(
    weekly,
    /bash scripts\/ci\/local\.sh/,
    'weekly Linux evidence must execute the full compiler harness containing runtime E2E checks'
  )

  console.log(`runtime E2E contract: ok (${requiredTests.length} required tests)`)
}

main()
