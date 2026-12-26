#!/usr/bin/env node
/**
 * Contract of `-D rust_thread_model` (haxe_rust-ku0w).
 *
 * Why: objects have atomic counters and locks so that threads can share them, and most programs never start a
 * thread. The `single` form leaves both out. Rust rejects an object that crosses threads in that form, but it
 * cannot see that each thread would have its own static variables, so the compiler refuses those programs.
 *
 * What: its output holds nothing meant for threads, both forms print the same, and every kind of program that may
 * use a second thread is refused with its reason. With `auto` such a program gets the shared form instead.
 */
const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawn, spawnSync } = require('node:child_process')

const repoRoot = path.resolve(__dirname, '..', '..')
const haxe = path.join(repoRoot, 'node_modules', '.bin', 'haxe')
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'thread-model-'))
const target = path.join(root, 'target')

const PROGRAM = `
interface Named { function name():String; }
class Cat implements Named {
	static var made = 0;
	public static var last:Null<Cat> = null;
	var lives = 9;
	public function new() { made++; last = this; }
	public function name() return 'cat $made with ' + lives--;
}
class Box<T> {
	var items:Array<T> = [];
	public function new() {}
	public function add(item:T, seen:T->Void) { items.push(item); seen(item); }
	public function everything():Array<Any> return [for (item in items) item];
}
class Main {
	static function main() {
		var box = new Box<Named>();
		var count = 0;
		for (_ in 0...3) box.add(new Cat(), named -> { count++; Sys.println(named.name()); });
		Sys.println(count + " " + Cat.last.name() + " " + box.everything().length);
		var ages = ["a" => 1, "b" => 2];
		for (key => age in ages) Cat.last = null;
		Sys.println(Cat.last == null);
	}
}`

function compile(name, source, args, extraFiles = {}) {
  const dir = path.join(root, name)
  fs.mkdirSync(dir, { recursive: true })
  for (const [file, text] of Object.entries({ 'Main.hx': source, ...extraFiles })) {
    fs.mkdirSync(path.dirname(path.join(dir, file)), { recursive: true })
    fs.writeFileSync(path.join(dir, file), text)
  }
  const out = path.join(dir, 'out')
  const result = spawnSync(
    haxe,
    ['-cp', dir, '-main', 'Main', '-lib', 'reflaxe.rust', '-D', `rust_output=${out}`, '-D', 'rust_no_build', ...args],
    { cwd: repoRoot, encoding: 'utf8' }
  )
  return { out, status: result.status, text: `${result.stdout}${result.stderr}` }
}

function generatedRust(out) {
  const files = fs.readdirSync(path.join(out, 'src'), { recursive: true }).filter((file) => file.endsWith('.rs'))
  return files.map((file) => fs.readFileSync(path.join(out, 'src', file), 'utf8')).join('\n')
}

function run(out) {
  const result = spawnSync('cargo', ['run', '-q'], {
    cwd: out,
    encoding: 'utf8',
    env: { ...process.env, CARGO_TARGET_DIR: target }
  })
  assert.equal(result.status, 0, result.stderr)
  return result.stdout
}

function refused(name, source, args, reason, extraFiles) {
  const result = compile(name, source, args, extraFiles)
  assert.notEqual(result.status, 0, `${name} must be refused`)
  assert.match(result.text, /HXRS-PROFILE-CONTRACT-ERROR/, result.text)
  assert.match(result.text, reason, result.text)
}

const SINGLE = ['-D', 'rust_thread_model=single']

/** Bounds written anywhere else reach the `single` form too, where Rust rejects them (it has happened). */
function onlyThreadModelWritesThreadBounds() {
  const compiler = path.join(repoRoot, 'src', 'reflaxe', 'rust')
  const others = fs.readdirSync(compiler, { recursive: true })
    .filter((name) => name.endsWith('.hx') && path.basename(name) !== 'ThreadModel.hx')
    .filter((name) => /RustPath\.single\("(Send|Sync)"\)/.test(fs.readFileSync(path.join(compiler, name), 'utf8')))
  assert.deepEqual(others, [], 'use ThreadModel.shareBounds() for Send and Sync')
  const dynamicValues = fs.readFileSync(path.join(repoRoot, 'runtime', 'hxrt', 'src', 'dynamic.rs'), 'utf8')
  assert.doesNotMatch(dynamicValues, /\bSend \+ Sync\b/, 'use HxShare for Send and Sync')
}

try {
  onlyThreadModelWritesThreadBounds()
  const shared = compile('shared', PROGRAM, [])
  assert.equal(shared.status, 0, shared.text)
  assert.match(generatedRust(shared.out), /Send \+ Sync/)
  assert.doesNotMatch(fs.readFileSync(path.join(shared.out, 'Cargo.toml'), 'utf8'), /single_thread/)

  const explicit = compile('explicit', PROGRAM, ['-D', 'rust_thread_model=shared'])
  assert.equal(explicit.status, 0, explicit.text)
  assert.equal(generatedRust(explicit.out), generatedRust(shared.out), '`shared` is the default')

  const single = compile('single', PROGRAM, SINGLE)
  assert.equal(single.status, 0, single.text)
  assert.doesNotMatch(generatedRust(single.out), /\bSend\b|\bSync\b|OnceLock|unsafe/)
  assert.match(generatedRust(single.out), /thread_local!/)
  assert.match(fs.readFileSync(path.join(single.out, 'Cargo.toml'), 'utf8'), /"single_thread"/)

  assert.equal(run(single.out), run(shared.out))

  const wrap = (body, imports = '') => `${imports}\nclass Main { static function main() { ${body} } }`
  refused('thread', wrap('sys.thread.Thread.create(() -> {});'), SINGLE, /`sys\.thread\.Thread` needs objects/)
  refused('socket', wrap('new sys.net.Socket().close();'), SINGLE, /`sys\.net\.Socket` needs objects/)
  // The standard library module that the program names, not the internal type behind it.
  refused('timer', wrap('haxe.Timer.delay(() -> {}, 1);'), SINGLE, /program: `haxe\.Timer` needs objects/)
  refused('main_loop', wrap('haxe.MainLoop.add(() -> {});'), SINGLE, /program: `haxe\.MainLoop` needs objects/)
  refused('http', wrap('new sys.Http("http://localhost").request();'), SINGLE, /program: `(sys|haxe)\.Http` needs objects/)
  refused('manual_feature', wrap('Sys.println(1);'), [...SINGLE, '-D', 'rust_hxrt_features=json, thread'], /`thread` in `-D rust_hxrt_features`/)
  refused(
    'rust_file',
    wrap('Sys.println(1);'),
    [...SINGLE, '-D', `rust_extra_src=${path.join(root, 'rust_file', 'native')}`],
    /the Rust file `helper\.rs`/,
    { 'native/helper.rs': 'pub fn help() {}\n' }
  )
  refused(
    'tests',
    'class Checks { @:rustTest public static function works():Bool return true; }\nclass Main { static function main() Checks.works(); }',
    SINGLE,
    /Cargo runs each `@:rustTest` on its own thread/
  )
  refused('no_runtime', wrap(''), [...SINGLE, '-D', 'reflaxe_rust_profile=metal', '-D', 'rust_no_hxrt'], /cannot be combined with `-D rust_no_hxrt`/)
  refused('wrong_value', wrap(''), ['-D', 'rust_thread_model=fast'], /must be `shared`, `single` or `auto`, not `fast`/)

  // `auto` takes the form without locks unless the program may need the other one. It never stops a program.
  const AUTO = ['-D', 'rust_thread_model=auto']
  const form = (out) => (/"single_thread"/.test(fs.readFileSync(path.join(out, 'Cargo.toml'), 'utf8')) ? 'single' : 'shared')
  function chosen(name, source, expected, args = [], extraFiles = {}) {
    const result = compile(name, source, [...AUTO, ...args], extraFiles)
    assert.equal(result.status, 0, result.text)
    assert.equal(form(result.out), expected, `${name}: ${result.text}`)
    return result
  }
  const automatic = chosen('auto_program', PROGRAM, 'single')
  assert.equal(generatedRust(automatic.out), generatedRust(single.out), '`auto` writes the same Rust as `single`')
  // Reading the clock loads the type for threads without using it.
  chosen('auto_clock', wrap('Sys.println(haxe.Timer.stamp() > 0);'), 'single')
  chosen('auto_process', wrap('new sys.io.Process("echo", []).close();'), 'single')
  chosen('auto_thread', wrap('sys.thread.Thread.create(() -> {});'), 'shared')
  chosen('auto_timer', wrap('haxe.Timer.delay(() -> {}, 1);'), 'shared')
  chosen('auto_http', wrap('new sys.Http("http://localhost").request();'), 'shared')
  chosen('auto_named_only', wrap('Sys.println(Locks.first == null);', 'class Locks { public static var first:Null<sys.thread.Mutex> = null; }'), 'shared')
  // Rust text that the compiler did not write could start a thread.
  chosen('auto_raw', wrap('var n:Int = untyped __rust__("1i32"); Sys.println(n);'), 'shared')
  chosen('auto_extern', wrap('Proc.id();', '@:native("std::process") extern class Proc { static function id():Int; }'), 'shared')
  chosen('auto_cargo', wrap('Sys.println(1);'), 'shared', ['-D', 'rust_cargo_deps=libc = "0.2"'])
  chosen('auto_file', wrap('Sys.println(1);'), 'shared', ['-D', `rust_extra_src=${path.join(root, 'auto_file', 'native')}`], {
    'native/helper.rs': 'pub fn help() {}\n'
  })
  chosen(
    'auto_tests',
    'class Checks { @:rustTest public static function works():Bool return true; }\nclass Main { static function main() Checks.works(); }',
    'shared'
  )

  // A compile server keeps generated text between requests, and an edit can change the form.
  const port = String(20000 + (process.pid % 20000))
  const server = spawn(haxe, ['--wait', port], { cwd: repoRoot, stdio: 'ignore', detached: true })
  try {
    const warm = ['--connect', port, '-D', 'reflaxe_rust_incremental', ...AUTO]
    // `Kept` is in its own file, so an edit of `Main` lets the server reuse its text. Each form declares its
    // static variable in another way.
    const kept = { 'Kept.hx': 'class Kept { public static var made = 0; public var n = 1; public function new() made++; }' }
    const body = (extra) => wrap(`Sys.println(new Kept().n + Kept.made); ${extra}`)
    const sources = [body(''), body('sys.thread.Thread.create(() -> {});'), body('')]
    for (const [step, source] of sources.entries()) {
      let result
      for (let attempt = 0; attempt < 40; attempt++) {
        result = compile('warm', source, warm, step === 0 ? kept : {})
        if (!/connect/i.test(result.text) || result.status === 0) break
        spawnSync('sleep', ['0.25'])
      }
      assert.equal(result.status, 0, result.text)
      assert.equal(form(result.out), step === 1 ? 'shared' : 'single')
      const cold = compile(`cold_${step}`, source, AUTO, kept)
      assert.equal(generatedRust(result.out), generatedRust(cold.out), `request ${step} equals a fresh compilation`)
    }
  } finally {
    process.kill(-server.pid)
  }
  console.log('[thread-model] OK')
} finally {
  fs.rmSync(root, { recursive: true, force: true })
}
