#!/usr/bin/env node
/**
 * Representation analysis per unit (incremental generation step 9a, haxe_rust-cddt).
 *
 * Why: the compile server should walk only the edited unit's typed bodies on a warm request and reuse
 * what the other units found. So representation analysis now scans each class, abstract implementation
 * and enum into a summary of its own, and `RepresentationUnitSummary.merge` combines them. The result
 * must be exactly what one shared scan of the whole program found.
 *
 * What: `-D reflaxe_rust_representation_split_check` runs the scan both split and unsplit (one shared
 * state, as before) and stops the build on the first difference, then prints what the merge combined.
 * The snapshot suite passes with it; this test makes sure the merge rules that the suite may not reach
 * are really used:
 * - a default argument, a constructor default and a read-only static constant, each reached from two
 *   units (one shared definition, taken once, the other copy compared);
 * - an inline function with an owned local array, inlined into three classes of two modules. With
 *   `-D keep_inline_positions` the inlined code keeps the inline function's positions, so the classes
 *   declare the array under one key (the counts are summed, which makes the array ineligible). Without
 *   the define Haxe gives inlined code the call site's position;
 * - a `@:generic` class whose method has an owned array: the instances share the method's position, so
 *   the merge takes the body from the first instance only, and each instance keeps a plain `Vec`;
 * - a struct inferred for `lib.Point`, whose decision the merge adds, and one for `lib.Vec` that a
 *   Dynamic crossing in `app.Other` demotes. The struct validator finds that crossing first. When only
 *   representation analysis finds one, the compiler demotes the struct and runs the analysis again
 *   (`collectRepresentationSnapshotWithInference`); AGENTS.md treats that as a missing validator rule,
 *   and no program is known to reach it, so no fixture covers it;
 * - an inline function with a Dynamic crossing, inlined into two classes of one module, so both save
 *   it under one base key and the merge numbers the second class's actions after the first's; and an
 *   inline `Reflect.field` whose anchored crossing the merge keeps once per program. Those programs
 *   then stop in lowering (haxe_rust-ijrg, haxe_rust-a050); the test checks the analysis and expects
 *   the stop.
 * Each compile runs in both module orders. The check must not change the generated Rust.
 */
const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { spawnSync } = require('node:child_process')

const repoRoot = path.resolve(__dirname, '..', '..')
const haxe = path.join(repoRoot, 'node_modules', '.bin', 'haxe')
const statsLine = /\[representation-split-check\] identical: (\d+) units, (\d+) shared definitions, (\d+) copies compared, (\d+) crossings renumbered, (\d+) anchored crossings kept once, (\d+) array counts summed, (\d+) array bodies kept once/

function sources(rightBody, extraPair = '') {
  return {
  'src/lib/Shared.hx': `package lib;

class Shared {
\tpublic static final LABEL:Dynamic = "label";

\tpublic static function describe(label:String, ?extra:Dynamic = "none"):String {
\t\treturn label + Std.string(extra);
\t}

\tpublic static inline function tally(count:Int):Int {
\t\tvar items = [for (i in 0...count) i];
\t\titems.push(count);
\t\treturn items.length;
\t}
}
`,
  'src/lib/Vec.hx': `package lib;

class Vec {
\tpublic final x:Int;
\tpublic final y:Int;

\tpublic function new(x:Int, y:Int) {
\t\tthis.x = x;
\t\tthis.y = y;
\t}
}
`,
  'src/lib/Box.hx': `package lib;

class Box {
\tpublic var value:Dynamic;

\tpublic function new(?value:Dynamic = "empty") {
\t\tthis.value = value;
\t}
}
`,
  'src/lib/Point.hx': `package lib;

class Point {
\tpublic final x:Int;
\tpublic final y:Int;

\tpublic function new(x:Int, y:Int) {
\t\tthis.x = x;
\t\tthis.y = y;
\t}
}
`,
  'src/lib/Bag.hx': `package lib;

@:generic
class Bag<T> {
\tpublic var first:T;

\tpublic function new(first:T) {
\t\tthis.first = first;
\t}

\tpublic function count(n:Int):Int {
\t\tvar items = [for (i in 0...n) i];
\t\titems.push(n);
\t\treturn items.length;
\t}
}
`,
  'src/app/Pair.hx': `package app;

import lib.Shared;

class Pair {${extraPair}
\tpublic static inline function marker():Dynamic {
\t\treturn "marker";
\t}

\tpublic static function left():Dynamic {
\t\treturn marker();
\t}

\tpublic static function leftCount():Int {
\t\treturn Shared.tally(2);
\t}
}

class Right {
\tpublic static function right():Dynamic {
\t\treturn ${rightBody};
\t}

\tpublic static function rightCount():Int {
\t\treturn Shared.tally(3);
\t}
}
`,
  'src/app/Other.hx': `package app;

import lib.Box;
import lib.Shared;
import lib.Vec;

class Other {
\tpublic static function run():String {
\t\treturn Shared.describe("other") + Std.string(new Box().value) + Std.string(Shared.LABEL);
\t}

\tpublic static function count():Int {
\t\treturn Shared.tally(4);
\t}

\tpublic static function boxed():Dynamic {
\t\treturn new Vec(1, 2);
\t}
}
`,
  'src/app/Main.hx': `package app;

import app.Pair;
import lib.Bag;
import lib.Box;
import lib.Point;
import lib.Shared;
import lib.Vec;

class Main {
\tstatic function main() {
\t\tSys.println(Shared.describe("main"));
\t\tSys.println(Shared.LABEL);
\t\tSys.println(new Box().value);
\t\tSys.println(Pair.left());
\t\tSys.println(Pair.leftCount());
\t\tSys.println(Right.right());
\t\tSys.println(Right.rightCount());
\t\tSys.println(Other.run());
\t\tSys.println(Other.count());
\t\tSys.println(Other.boxed() != null);
\t\tSys.println(new Vec(3, 4).x);
\t\tvar point = new Point(5, 6);
\t\tSys.println(point.x + point.y);
\t\tSys.println(new Bag<Int>(1).count(2) + new Bag<String>("s").count(3));
\t}
}
`
}
}

function writeFiles(root, files) {
  for (const [relativePath, content] of Object.entries(files)) {
    const absolutePath = path.join(root, relativePath)
    fs.mkdirSync(path.dirname(absolutePath), { recursive: true })
    fs.writeFileSync(absolutePath, content)
  }
}

function writeRepositoryHaxeScope(dir) {
  fs.mkdirSync(path.join(dir, 'haxe_libraries'), { recursive: true })
  fs.copyFileSync(path.join(repoRoot, '.haxerc'), path.join(dir, '.haxerc'))
  for (const library of fs.readdirSync(path.join(repoRoot, 'haxe_libraries')).filter((name) => name.endsWith('.hxml'))) {
    const text = fs.readFileSync(path.join(repoRoot, 'haxe_libraries', library), 'utf8')
    fs.writeFileSync(path.join(dir, 'haxe_libraries', library), text.split('${SCOPE_DIR}').join(repoRoot))
  }
}

function compile(cwd, out, extra) {
  const result = spawnSync(haxe, ['-cp', path.join(cwd, 'src'), '-lib', 'reflaxe.rust', '-main', 'app.Main', '-D', 'rust_no_build',
    '-D', 'keep_inline_positions', '-D', 'rust_value_struct_inference_report', '-D', `rust_output=${out}`, ...extra], { cwd, encoding: 'utf8', env: process.env, timeout: 300_000 })
  return { status: result.status, text: `${result.stdout || ''}${result.stderr || ''}` }
}

function readTree(dir) {
  const files = new Map()
  function walk(current) {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const absolute = path.join(current, entry.name)
      if (entry.isDirectory()) {
        if (entry.name !== 'target')
          walk(absolute)
      } else {
        files.set(path.relative(dir, absolute), fs.readFileSync(absolute, 'utf8'))
      }
    }
  }
  walk(dir)
  return files
}

function assertSameTree(expectedDir, actualDir, label) {
  const expected = readTree(expectedDir)
  const actual = readTree(actualDir)
  assert.deepEqual([...actual.keys()].sort(), [...expected.keys()].sort(), `${label}: the same files must be written`)
  for (const [file, text] of expected)
    assert.equal(actual.get(file), text, `${label}: ${file} must be identical`)
}

function checkedCompile(root, label, out, order) {
  const result = compile(root, out, ['-D', 'reflaxe_rust_representation_split_check', ...order])
  const match = statsLine.exec(result.text)
  assert.ok(match, `${label}: the per-unit analysis must equal the shared scan, and the check must report what it compared:\n${result.text}`)
  const [units, shared, compared, renumbered, anchored, summed, bodies] = match.slice(1).map(Number)
  return { result, units, shared, compared, renumbered, anchored, summed, bodies }
}

const orders = [[], ['-D', 'reflaxe_rust_reverse_module_order']]
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-representation-split-'))
try {
  const summaries = []

  // A valid program: shared definitions, an owned array inlined into classes of two modules, and two
  // inferred structs, one demoted by a crossing in another module.
  const valid = path.join(root, 'valid')
  writeFiles(valid, sources('Pair.left()'))
  writeRepositoryHaxeScope(valid)
  const plain = path.join(root, 'out-plain')
  const plainResult = compile(valid, plain, [])
  assert.equal(plainResult.status, 0, `the program must compile:\n${plainResult.text}`)
  assert.doesNotMatch(plainResult.text, statsLine, 'without the check define nothing is compared or printed')
  const inference = fs.readFileSync(path.join(plain, 'value_struct_inference.txt'), 'utf8')
  assert.match(inference, /^accepted\|lib\.Point\|/m, `lib.Point must be inferred as a struct, so the merge adds its decision:\n${inference}`)
  assert.match(inference, /^rejected\|lib\.Vec\|use\|src\/app\/Other\.hx:\d+\|[^\n]*cannot be stored as `Dynamic`/m,
    `lib.Vec must be demoted by the Dynamic crossing in app.Other:\n${inference}`)
  for (const instance of ['lib_bag_int.rs', 'lib_bag_string.rs']) {
    const text = fs.readFileSync(path.join(plain, 'src', instance), 'utf8')
    assert.match(text, /let mut items: Vec<i32>/, `the owned array of each @:generic instance must stay a plain Vec (${instance}):\n${text}`)
  }
  for (const order of orders) {
    const label = order.length > 0 ? 'reverse module order' : 'module order'
    const out = path.join(root, `out-check-${order.length}`)
    const { result, units, shared, compared, summed, bodies } = checkedCompile(valid, label, out, order)
    assert.equal(result.status, 0, `${label}: the program must compile with the check:\n${result.text}`)
    assert.ok(units >= 5, `${label}: every class is a unit of its own (${units})`)
    assert.ok(shared >= 3, `${label}: the default argument, the constructor default and the static constant are shared definitions (${shared})`)
    assert.ok(compared >= 3, `${label}: the second unit's copy of each shared definition is compared (${compared})`)
    assert.ok(summed >= 2, `${label}: the array inlined into three classes of two modules has its counts summed (${summed})`)
    assert.ok(bodies >= 1, `${label}: the instances of the @:generic class share one method body, taken once (${bodies})`)
    assertSameTree(plain, out, label)
    summaries.push(`${label}: ${units} units, ${shared} shared definitions, ${compared} copies compared, ${summed} array counts summed, ${bodies} array bodies kept once`)
  }

  // A Dynamic crossing inlined into two classes of one module: both save it under one base key, and the
  // merge numbers the second class's actions after the first's. The build then stops at the guard
  // against one unit's lowering depending on another's (haxe_rust-ijrg); the analysis check runs first.
  const crossing = path.join(root, 'crossing')
  writeFiles(crossing, sources('Pair.marker()'))
  writeRepositoryHaxeScope(crossing)
  for (const order of orders) {
    const label = `shared crossing, ${order.length > 0 ? 'reverse module order' : 'module order'}`
    const { result, renumbered } = checkedCompile(crossing, label, path.join(root, `out-crossing-${order.length}`), order)
    assert.ok(renumbered >= 1, `${label}: the crossing inlined into two classes of one module is renumbered (${renumbered})`)
    assert.notEqual(result.status, 0, `${label}: the cross-unit guard stops the build until haxe_rust-ijrg is fixed`)
    assert.match(result.text, /ordinary uses of the saved actions at `app\.Pair\|src\/app\/Pair\.hx\|[^`]*` were recorded by both `class:app\.Pair` and `class:app\.Right`/,
      `${label}: the build must stop at the cross-unit guard:\n${result.text}`)
    summaries.push(`${label}: ${renumbered} crossings renumbered`)
  }

  // A crossing saved for an anchor (`Reflect.field`), inlined into two classes of one module, is kept once
  // per program, as one shared scan kept it. The build then stops in lowering (haxe_rust-ijrg,
  // haxe_rust-a050); only the analysis is checked.
  const anchoredDir = path.join(root, 'anchored')
  const peek = '\n\tpublic static inline function peek(o:lib.Vec):Dynamic {\n\t\treturn Reflect.field(o, "x");\n\t}\n\n'
    + '\tpublic static function look():Dynamic {\n\t\treturn peek(new lib.Vec(1, 2));\n\t}\n'
  writeFiles(anchoredDir, sources('Pair.peek(new lib.Vec(3, 4))', peek))
  writeRepositoryHaxeScope(anchoredDir)
  for (const order of orders) {
    const label = `anchored crossing, ${order.length > 0 ? 'reverse module order' : 'module order'}`
    const { result, anchored } = checkedCompile(anchoredDir, label, path.join(root, `out-anchored-${order.length}`), order)
    assert.ok(anchored >= 1, `${label}: the anchored crossing inlined into two classes is kept once (${anchored})`)
    assert.notEqual(result.status, 0, `${label}: lowering stops until haxe_rust-ijrg and haxe_rust-a050 are fixed`)
    summaries.push(`${label}: ${anchored} anchored crossings kept once`)
  }
  console.log(`[representation-split] OK (${summaries.join('; ')})`)
} finally {
  fs.rmSync(root, { recursive: true, force: true })
}
