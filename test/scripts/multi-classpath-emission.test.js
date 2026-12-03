#!/usr/bin/env node
/**
 * Multi-class-path emission contract (haxe_rust-zl8j).
 *
 * Why: Haxe emits every kept non-extern type whatever class path it came from. The Rust target used to
 * emit only the working directory and the main class's class path, so a second `-cp` or a pure-Haxe
 * `-lib` was typed and named by generated code but never written, and Cargo failed with no Haxe error.
 *
 * What: compiles a program from an unrelated working directory with its main class, a second class
 * path, and a local `-lib`, then requires every module, a clean Cargo build, and the expected output.
 * A second case requires the crate-identity collision diagnostic for two class paths whose modules map
 * to the same Rust module name.
 */
const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')

const repoRoot = path.resolve(__dirname, '..', '..')
const haxe = path.join(repoRoot, 'node_modules', '.bin', 'haxe')

function writeFiles(root, files) {
  for (const [relativePath, content] of Object.entries(files)) {
    const absolutePath = path.join(root, relativePath)
    fs.mkdirSync(path.dirname(absolutePath), { recursive: true })
    fs.writeFileSync(absolutePath, content)
  }
}

function writeRepositoryHaxeScope(dir, extraLibraries) {
  fs.mkdirSync(path.join(dir, 'haxe_libraries'), { recursive: true })
  fs.copyFileSync(path.join(repoRoot, '.haxerc'), path.join(dir, '.haxerc'))
  for (const library of fs.readdirSync(path.join(repoRoot, 'haxe_libraries')).filter((name) => name.endsWith('.hxml'))) {
    const text = fs.readFileSync(path.join(repoRoot, 'haxe_libraries', library), 'utf8')
    fs.writeFileSync(path.join(dir, 'haxe_libraries', library), text.split('${SCOPE_DIR}').join(repoRoot))
  }
  for (const [name, text] of Object.entries(extraLibraries)) {
    fs.writeFileSync(path.join(dir, 'haxe_libraries', `${name}.hxml`), text)
  }
}

function compile(cwd, args) {
  return spawnSync(haxe, args, { cwd, encoding: 'utf8', env: process.env })
}

function output(result) {
  return `${result.stdout || ''}${result.stderr || ''}`
}

const SOURCES = {
  'app/src/app/Main.hx': `package app;

import mylib.Greeter;
import shared.Shape;
import shared.model.Point;

class Main {
\tstatic function main() {
\t\tvar point = new Point(1, 2);
\t\tvar shape:Shape = Circle(point, 3);
\t\tvar radius = switch (shape) {
\t\t\tcase Circle(_, r): r;
\t\t\tcase Empty: 0;
\t\t};
\t\tSys.println(Greeter.greet("zl8j") + " " + point.sum() + " " + radius);
\t\tSys.println(Greeter.describe([1, 2, 3]));
\t}
}
`,
  'shared/src/shared/Shape.hx': `package shared;

import shared.model.Point;

enum Shape {
\tCircle(center:Point, radius:Int);
\tEmpty;
}
`,
  'shared/src/shared/model/Point.hx': `package shared.model;

class Point {
\tpublic var x:Int;
\tpublic var y:Int;

\tpublic function new(x:Int, y:Int) {
\t\tthis.x = x;
\t\tthis.y = y;
\t}

\tpublic function sum():Int {
\t\treturn x + y;
\t}
}
`,
  'libs/mylib/src/mylib/Greeter.hx': `package mylib;

class Greeter {
\tpublic static function greet(name:String):String {
\t\treturn "hello " + name;
\t}

\tpublic static function describe(values:Array<Int>):String {
\t\tvar counts = new Map<String, Int>();
\t\tcounts.set("n", values.length);
\t\treturn "n=" + counts.get("n");
\t}
}
`
}

function emitsEveryClassPath() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-multi-classpath-'))
  try {
    writeFiles(root, SOURCES)
    const cwd = path.join(root, 'cwd')
    writeRepositoryHaxeScope(cwd, {
      mylib: `-cp ${path.join(root, 'libs', 'mylib', 'src')}\n-D mylib=1.0.0\n`
    })
    const out = path.join(root, 'out')
    const result = compile(cwd, [
      '-cp', path.join(root, 'app', 'src'),
      '-cp', path.join(root, 'shared', 'src'),
      '-lib', 'mylib',
      '-lib', 'reflaxe.rust',
      '-D', 'rust_no_build',
      '-D', `rust_output=${out}`,
      '-main', 'app.Main'
    ])
    assert.equal(result.status, 0, output(result))
    for (const module of ['shared_model_point.rs', 'shared_shape.rs', 'mylib_greeter.rs']) {
      assert.ok(fs.existsSync(path.join(out, 'src', module)), `missing ${module}; generated: ${fs.readdirSync(path.join(out, 'src')).join(', ')}`)
    }
    const declared = spawnSync(process.execPath, [path.join(repoRoot, 'scripts', 'ci', 'check-declared-rust-modules.js'), out], { encoding: 'utf8' })
    assert.equal(declared.status, 0, output(declared))
    const target = path.join(root, 'target')
    const run = spawnSync('cargo', ['run', '-q', '--manifest-path', path.join(out, 'Cargo.toml')], {
      encoding: 'utf8',
      env: { ...process.env, CARGO_TARGET_DIR: target }
    })
    assert.equal(run.status, 0, output(run))
    assert.equal(run.stdout, 'hello zl8j 3 3\nn=3\n')
  } finally {
    fs.rmSync(root, { recursive: true, force: true })
  }
}

function reportsModuleNameCollision() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-multi-classpath-collision-'))
  try {
    writeFiles(root, {
      'shared/src/shared/model/Point.hx': SOURCES['shared/src/shared/model/Point.hx'],
      'other/src/shared/ModelPoint.hx': `package shared;

class ModelPoint {
\tpublic static function name():String {
\t\treturn "model point";
\t}
}
`,
      'app/src/app/Main.hx': `package app;

class Main {
\tstatic function main() {
\t\tSys.println(shared.ModelPoint.name() + " " + new shared.model.Point(1, 1).sum());
\t}
}
`
    })
    const cwd = path.join(root, 'cwd')
    writeRepositoryHaxeScope(cwd, {})
    const result = compile(cwd, [
      '-cp', path.join(root, 'app', 'src'),
      '-cp', path.join(root, 'shared', 'src'),
      '-cp', path.join(root, 'other', 'src'),
      '-lib', 'reflaxe.rust',
      '-D', 'rust_no_build',
      '-D', `rust_output=${path.join(root, 'out')}`,
      '-main', 'app.Main'
    ])
    assert.notEqual(result.status, 0, 'two modules mapping to one Rust module name must fail')
    assert.match(output(result), /\[HXRS-CARGO-CRATE-IDENTITY-CONFLICT\]/)
  } finally {
    fs.rmSync(root, { recursive: true, force: true })
  }
}

emitsEveryClassPath()
reportsModuleNameCollision()
console.log('[multi-classpath-emission] OK')
