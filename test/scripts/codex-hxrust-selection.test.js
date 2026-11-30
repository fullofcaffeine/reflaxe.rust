#!/usr/bin/env node
const assert = require('assert')
const cp = require('child_process')
const fs = require('fs')
const os = require('os')
const path = require('path')

// Exercise the real wrapper against a disposable application. The compiler that
// owns the command must win over an unrelated inherited checkout selection.
const root = fs.realpathSync(path.resolve(__dirname, '../..'))
const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'hxrs-consumer-selection-'))
try {
  const app = path.join(temp, 'app with spaces')
  fs.mkdirSync(app)
  fs.writeFileSync(path.join(app, 'observe.js'), `
const fs = require('fs')
fs.writeFileSync(process.env.SELECTION_RESULT, JSON.stringify({
  root: process.env.HAXE_RUST_ROOT, command: process.argv[2] || process.env.npm_lifecycle_event
}))
process.exit(Number(process.env.SELECTION_EXIT || 0))
`)
  fs.mkdirSync(path.join(app, 'scripts'))
  fs.writeFileSync(path.join(app, 'scripts/run-haxe-rust.sh'), '#!/usr/bin/env bash\nexec node observe.js "$1"\n')
  fs.writeFileSync(path.join(app, 'package.json'), JSON.stringify({
    private: true,
    scripts: Object.fromEntries(['test:generated-cargo', 'hx:metal', 'hx:portable'].map(name => [name, 'node observe.js']))
  }))
  const resultFile = path.join(temp, 'result.json')
  for (const [mode, command] of [['generated-cargo', 'test:generated-cargo'], ['metal', 'hxml/metal.checkout.hxml'], ['portable', 'hxml/portable.checkout.hxml']]) {
    for (const inherited of ['', path.join(temp, 'wrong compiler')]) {
      fs.rmSync(resultFile, { force: true })
      const result = cp.spawnSync('bash', [path.join(root, 'scripts/ci/check-codex-hxrust-smoke.sh')], {
        cwd: temp, encoding: 'utf8',
        env: { ...process.env, CODEX_HXRUST_DIR: app, CODEX_HXRUST_QA_MODE: mode,
          HAXE_RUST_ROOT: inherited, SELECTION_RESULT: resultFile, SELECTION_EXIT: '0' }
      })
      assert.strictEqual(result.status, 0, result.stdout + result.stderr)
      assert.deepStrictEqual(JSON.parse(fs.readFileSync(resultFile)), { root, command })
    }
  }
  const failed = cp.spawnSync('bash', [path.join(root, 'scripts/ci/check-codex-hxrust-smoke.sh')], {
    cwd: temp, encoding: 'utf8',
    env: { ...process.env, CODEX_HXRUST_DIR: app, CODEX_HXRUST_QA_MODE: 'generated-cargo',
      SELECTION_RESULT: resultFile, SELECTION_EXIT: '23' }
  })
  assert.notStrictEqual(failed.status, 0, 'consumer failure must fail the compiler check')
  console.log('[codex-hxrust-selection-test] OK')
} finally {
  fs.rmSync(temp, { recursive: true, force: true })
}
