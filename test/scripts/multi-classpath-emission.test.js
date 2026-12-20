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
 * to the same Rust module name. The last cases require the generated-file conflict diagnostic, in both
 * layouts, when another declaration takes a class's Rust path with `@:native` (haxe_rust-6fgj) and when
 * a root class `Main` would share `src/main.rs` with the main class (haxe_rust-14ou).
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

// With nested modules, `Box` (a Rust keyword, escaped to `box_`) and `Box_` both lower to `src/app/box_.rs`.
// The flat root-name check cannot see it, because their flat aliases differ (`app_box`, `app_box_`). Root-package
// `FooBar` and `Foo_bar` both lower to `src/foo_bar.rs`; that check deduplicates root names, so it misses them too.
function reportsNestedModulePathCollision() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-nested-module-collision-'))
  try {
    writeFiles(root, {
      'app/src/app/Box.hx': 'package app;\n\nclass Box {\n\tpublic var v = 1;\n\n\tpublic function new() {}\n}\n',
      'app/src/app/Box_.hx': 'package app;\n\nclass Box_ {\n\tpublic var w = 2;\n\n\tpublic function new() {}\n}\n',
      'app/src/app/Main.hx': `package app;

class Main {
\tstatic function main() {
\t\tSys.println(new Box().v + new Box_().w);
\t}
}
`
    })
    const cwd = path.join(root, 'cwd')
    writeRepositoryHaxeScope(cwd, {})
    const args = [
      '-cp', path.join(root, 'app', 'src'),
      '-lib', 'reflaxe.rust',
      '-D', 'rust_no_build',
      '-main', 'app.Main'
    ]
    const nested = compile(cwd, [...args, '-D', 'rust_nested_modules', '-D', `rust_output=${path.join(root, 'nested')}`])
    assert.notEqual(nested.status, 0, 'two declarations lowering to one nested Rust module must fail')
    assert.match(output(nested), /\[HXRS-GENERATED-MODULE-PATH-CONFLICT\] class `app\.Box` and class `app\.Box_` both lower to Rust module `app::box_`/)
    const flat = compile(cwd, [...args, '-D', `rust_output=${path.join(root, 'flat')}`])
    assert.equal(flat.status, 0, `the flat layout gives them distinct modules: ${output(flat)}`)

    writeFiles(root, {
      'root/src/FooBar.hx': 'class FooBar {\n\tpublic var a = 3;\n\n\tpublic function new() {}\n}\n',
      'root/src/Foo_bar.hx': 'class Foo_bar {\n\tpublic var b = 4;\n\n\tpublic function new() {}\n}\n',
      'root/src/app/Main.hx': `package app;

class Main {
\tstatic function main() {
\t\tSys.println(new FooBar().a + new Foo_bar().b);
\t}
}
`
    })
    const rootPair = compile(cwd, [
      '-cp', path.join(root, 'root', 'src'),
      '-lib', 'reflaxe.rust',
      '-D', 'rust_no_build',
      '-D', 'rust_nested_modules',
      '-D', `rust_output=${path.join(root, 'root-nested')}`,
      '-main', 'app.Main'
    ])
    assert.notEqual(rootPair.status, 0, 'two root-package declarations lowering to one Rust module must fail')
    assert.match(output(rootPair), /\[HXRS-GENERATED-MODULE-PATH-CONFLICT\] class `FooBar` and class `Foo_bar` both lower to Rust module `foo_bar` \(file `src\/foo_bar\.rs`\)/)
  } finally {
    fs.rmSync(root, { recursive: true, force: true })
  }
}

// Two declarations that would print into one file: `a.Bar` takes root `Foo`'s Rust path with `@:native`, and
// a root class `Main` would share `src/main.rs` with the main class `app.App`. Both layouts must stop with
// an error naming both declarations and the file, instead of writing one file with two definitions.
function reportsGeneratedFileConflicts() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-generated-file-conflict-'))
  try {
    writeFiles(root, {
      'native/src/Foo.hx': 'class Foo {\n\tpublic static function one():Int {\n\t\treturn 1;\n\t}\n}\n',
      'native/src/a/Bar.hx': 'package a;\n\n@:native("Foo")\nclass Bar {\n\tpublic static function two():Int {\n\t\treturn 2;\n\t}\n}\n',
      'native/src/app/Main.hx': 'package app;\n\nclass Main {\n\tstatic function main() {\n\t\tSys.println(Foo.one() + a.Bar.two());\n\t}\n}\n',
      'main/src/Main.hx': 'class Main {\n\tpublic var v = 3;\n\n\tpublic function new() {}\n}\n',
      'main/src/app/App.hx': 'package app;\n\nclass App {\n\tstatic function main() {\n\t\tSys.println(new Main().v);\n\t}\n}\n',
      'enum/src/Main.hx': 'enum Main {\n\tFirst;\n\tSecond;\n}\n',
      'enum/src/app/App.hx': 'package app;\n\nclass App {\n\tstatic function main() {\n\t\tSys.println(Main.First == Main.Second);\n\t}\n}\n',
      // Types that print no file must not count: an `extern` class, and a class with `@:extern` metadata,
      // which Reflaxe skips although it has no `extern` keyword.
      'extern/src/Foo.hx': 'class Foo {\n\tpublic static function one():Int {\n\t\treturn 1;\n\t}\n}\n',
      'extern/src/a/Bar.hx': 'package a;\n\n@:native("Foo")\nextern class Bar {\n\tpublic static function two():Int;\n}\n',
      'extern/src/a/Baz.hx': 'package a;\n\n@:extern\n@:native("Foo")\nclass Baz {\n\tpublic static function three():Int {\n\t\treturn 3;\n\t}\n}\n',
      'extern/src/app/Main.hx': 'package app;\n\nclass Main {\n\tstatic function main() {\n\t\tSys.println(Foo.one());\n\t}\n}\n'
    })
    const cwd = path.join(root, 'cwd')
    writeRepositoryHaxeScope(cwd, {})
    const cases = [
      {
        dir: 'native',
        main: 'app.Main',
        file: 'src/foo.rs',
        message: /\[HXRS-GENERATED-MODULE-PATH-CONFLICT\] class `Foo` and class `a\.Bar` \(`@:native\("Foo"\)`\) are both generated into file `src\/foo\.rs`/,
        // The error points at the class that `@:native` moved into the file.
        at: /a[\\/]Bar\.hx:\d+: [^\n]*HXRS-GENERATED-MODULE-PATH-CONFLICT/
      },
      {
        dir: 'main',
        main: 'app.App',
        file: 'src/main.rs',
        message: /\[HXRS-GENERATED-MODULE-PATH-CONFLICT\] class `Main` and class `app\.App` \(the main class\) are both generated into file `src\/main\.rs`/,
        at: /src[\\/]Main\.hx:\d+: [^\n]*HXRS-GENERATED-MODULE-PATH-CONFLICT/
      },
      {
        dir: 'enum',
        main: 'app.App',
        file: 'src/main.rs',
        message: /\[HXRS-GENERATED-MODULE-PATH-CONFLICT\] class `app\.App` \(the main class\) and enum `Main` are both generated into file `src\/main\.rs`/,
        at: /src[\\/]Main\.hx:\d+: [^\n]*HXRS-GENERATED-MODULE-PATH-CONFLICT/
      }
    ]
    for (const { dir, main, file, message, at } of cases) {
      for (const layout of [[], ['-D', 'rust_nested_modules']]) {
        for (const order of [[], ['-D', 'reflaxe_rust_reverse_module_order']]) {
          const label = `${dir} (${layout.length > 0 ? 'nested' : 'flat'}${order.length > 0 ? ', reverse module order' : ''})`
          const out = path.join(root, `out-${dir}-${layout.length}-${order.length}`)
          const result = compile(cwd, ['-cp', path.join(root, dir, 'src'), '-lib', 'reflaxe.rust', '-D', 'rust_no_build', ...layout, ...order,
            '-D', `rust_output=${out}`, '-main', main])
          assert.notEqual(result.status, 0, `${label}: two declarations generated into one file must fail`)
          assert.match(output(result), message, `${label}: the error must name both declarations and the file:\n${output(result)}`)
          assert.match(output(result), at, `${label}: the error must point at the declaration that moved into the file:\n${output(result)}`)
          assert.ok(!fs.existsSync(path.join(out, file)), `${label}: the check must stop the build before any Rust file is written`)
        }
      }
    }
    for (const layout of [[], ['-D', 'rust_nested_modules']]) {
      const label = `extern (${layout.length > 0 ? 'nested' : 'flat'})`
      const out = path.join(root, `out-extern-${layout.length}`)
      const result = compile(cwd, ['-cp', path.join(root, 'extern', 'src'), '-lib', 'reflaxe.rust', '-D', 'rust_no_build', ...layout,
        '-D', `rust_output=${out}`, '-main', 'app.Main'])
      assert.equal(result.status, 0, `${label}: extern and @:extern types print no file and must not conflict:\n${output(result)}`)
      assert.ok(fs.existsSync(path.join(out, 'src', 'foo.rs')), `${label}: the real class Foo must still be written`)
    }
  } finally {
    fs.rmSync(root, { recursive: true, force: true })
  }
}

// Haxe rewrites each extern to the path of a concrete type in the same module.
// Visiting the extern first must not suppress the concrete Rust file or its declaration.
function emitsConcreteTypesBesideNativeExterns() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-native-extern-'))
  try {
    const cwd = path.join(root, 'cwd')
    writeRepositoryHaxeScope(cwd, {})
    writeFiles(root, {
      'src/Main.hx': `@:native("Foo")
extern class OtherFoo {}

class Foo {
\tpublic static function value():Int {
\t\treturn 41;
\t}
}

@:native("Choice")
extern enum OtherChoice {
\tSkip;
}

enum Choice {
\tAdd(n:Int);
\tEmpty;
}

class Main {
\tstatic function delta(choice:Choice):Int {
\t\treturn switch choice {
\t\t\tcase Add(n): n;
\t\t\tcase Empty: 0;
\t\t};
\t}

\tstatic function main() {
\t\tSys.println(Foo.value() + delta(Choice.Add(1)));
\t}
}
`
    })
    for (const order of ['normal', 'reverse']) {
      const out = path.join(root, order)
      const flags = order === 'reverse' ? ['-D', 'reflaxe_rust_reverse_module_order'] : []
      const result = compile(cwd, ['-cp', path.join(root, 'src'), '-lib', 'reflaxe.rust', '-D', 'rust_no_build',
        ...flags, '-D', `rust_output=${out}`, '-main', 'Main'])
      assert.equal(result.status, 0, output(result))
      const main = fs.readFileSync(path.join(out, 'src', 'main.rs'), 'utf8')
      for (const name of ['foo', 'choice']) {
        assert.ok(fs.existsSync(path.join(out, 'src', name + '.rs')), `${order}: missing concrete ${name}.rs beside its extern alias`)
        assert.ok(main.includes(`mod ${name};`), `${order}: missing crate-root declaration for ${name}`)
      }
    }
  } finally {
    fs.rmSync(root, { recursive: true, force: true })
  }
}

emitsConcreteTypesBesideNativeExterns()
emitsEveryClassPath()
reportsModuleNameCollision()
reportsNestedModulePathCollision()
reportsGeneratedFileConflicts()
console.log('[multi-classpath-emission] OK')
