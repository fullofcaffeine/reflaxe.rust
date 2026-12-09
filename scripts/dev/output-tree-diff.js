#!/usr/bin/env node
/**
 * Compares everything two versions of the compiler write for the same programs.
 *
 * Why
 * - The snapshot suite compares only the Rust sources: `test/run-snapshots.sh` skips `rust-source-map.json`
 *   and `_GeneratedFiles.json`, no `intended/` tree holds the report files, and warnings are not compared.
 *   A refactor that must not change output (for example the incremental-generation effect ledger,
 *   haxe_rust-cddt.8) needs a check that covers all of them.
 *
 * What
 * - Compiles a list of fixtures with the working tree's compiler and with the compiler of a base commit,
 *   with every report define on, and compares, per fixture: the exit status, every output file (by
 *   SHA-256 after replacing each checkout's root path with `<root>`), and the compiler's stderr lines.
 * - Prints each difference and exits 1 if there is one.
 *
 * How
 * - The base commit is checked out into a temporary detached worktree that shares this checkout's
 *   `node_modules`. Each fixture compiles from its own directory, so lix resolves `reflaxe.rust` to the
 *   checkout being measured. Both sides write to the same output path, one after the other, so absolute
 *   paths inside the output are equal.
 *
 * Usage
 *   node scripts/dev/output-tree-diff.js [--base <git ref>] [--keep] [<dir>[:<hxml>] ...]
 * - `--base` defaults to the merge base of HEAD and origin/main. Uncommitted changes count as the new side.
 * - Fixture arguments are directories relative to the repository root; the default list is below.
 * - `--keep` leaves the temporary folder (both output trees' hashes and logs) for inspection.
 */
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const compileTimeoutMs = 15 * 60 * 1000;

// The module-order fixtures (test/scripts/module-order-independence.test.js) plus two that turn on the
// metal, fallback and Dynamic-crossing reports.
const defaultFixtures = [
  "test/snapshot/inheritance_override",
  "test/snapshot/generics_inheritance",
  "test/snapshot/generics_interface",
  "test/snapshot/interface_basic",
  "test/snapshot/enum_switch",
  "test/snapshot/reflect_basic",
  "test/snapshot/type_parameter_path_collision_class_first",
  "test/snapshot/dynamic_string_members",
  "test/snapshot/dynamic_string_members:compile.metal.hxml",
  "test/snapshot/inferred_value_struct",
  "test/snapshot/portable_facade_contract_report",
  "test/snapshot/tui_todo",
  "test/snapshot/haxe_crypto_smoke",
  "test/snapshot/sys_db_mysql_compile",
  "test/contract/generated_reports",
  "test/positive/representation_borrow_dynamic",
];

const reportDefines = [
  "rust_contract_report",
  "rust_runtime_plan_report",
  "rust_optimizer_plan_report",
  "rust_representation_crossing_audit",
  "rust_value_struct_inference_report",
];

function git(args, options = {}) {
  const result = spawnSync("git", args, { cwd: root, encoding: "utf8", ...options });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `git ${args.join(" ")} failed:\n${result.stderr}`);
  return result.stdout.trim();
}

function parseArgs(argv) {
  const options = { base: null, keep: false, fixtures: [] };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--base") options.base = argv[++i];
    else if (arg === "--keep") options.keep = true;
    else if (arg === "--help" || arg === "-h") {
      console.log("usage: node scripts/dev/output-tree-diff.js [--base <git ref>] [--keep] [<dir>[:<hxml>] ...]");
      process.exit(0);
    } else options.fixtures.push(arg);
  }
  if (options.fixtures.length === 0) options.fixtures = defaultFixtures;
  if (options.base == null) options.base = git(["merge-base", "HEAD", "origin/main"]);
  return options;
}

/**
 * `dir[:hxml]` -> { dir, hxml, name } with a file-system-safe name for the output folder. The name must not
 * end in `.hxml`: the lix `haxe` shim reads any argument ending in `.hxml` as a build file.
 */
function fixtureSpec(text) {
  const [dir, hxml = "compile.hxml"] = text.split(":");
  return { dir, hxml, name: `${dir}_${hxml.replace(/\.hxml$/, "")}`.replace(/[^A-Za-z0-9_-]+/g, "_") };
}

/** Every file under `dir` as relative path -> SHA-256 of its bytes with each checkout root replaced. */
function hashTree(dir, roots) {
  const hashes = {};
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      if (entry.isDirectory()) {
        if (entry.name !== "target") walk(full);
        continue;
      }
      let bytes = fs.readFileSync(full);
      if (!bytes.includes(0)) bytes = Buffer.from(normalize(bytes.toString("utf8"), roots), "utf8");
      hashes[path.relative(dir, full).split(path.sep).join("/")] = crypto.createHash("sha256").update(bytes).digest("hex");
    }
  };
  if (fs.existsSync(dir)) walk(dir);
  return hashes;
}

function normalize(text, roots) {
  let out = text;
  for (const [from, to] of roots) out = out.split(from).join(to);
  return out;
}

function compile(checkout, spec, output, roots) {
  fs.rmSync(output, { recursive: true, force: true });
  const args = [spec.hxml, "-D", "rust_no_build", "-D", `rust_output=${output}`];
  for (const define of reportDefines) args.push("-D", define);
  const result = spawnSync(path.join(checkout, "node_modules", ".bin", "haxe"), args, {
    cwd: path.join(checkout, spec.dir),
    encoding: "utf8",
    timeout: compileTimeoutMs,
  });
  assert.ifError(result.error);
  const stderr = normalize(`${result.stdout}${result.stderr}`, roots).split("\n").filter((line) => line.trim() !== "");
  return { status: result.status, stderr, files: hashTree(output, roots) };
}

function compare(name, base, head) {
  const differences = [];
  // A comparison of two failed builds proves nothing, so a failed compile on either side is a difference.
  for (const [side, result] of [["base", base], ["new", head]]) {
    if (result.status !== 0) differences.push(`${side} compile failed (exit ${result.status}): ${result.stderr.slice(-3).join(" | ")}`);
    else if (Object.keys(result.files).length === 0) differences.push(`${side} compile wrote no files`);
  }
  if (base.status !== head.status) differences.push(`exit status ${base.status} -> ${head.status}`);
  const paths = new Set([...Object.keys(base.files), ...Object.keys(head.files)]);
  for (const file of [...paths].sort()) {
    if (!(file in head.files)) differences.push(`only in base: ${file}`);
    else if (!(file in base.files)) differences.push(`only in new: ${file}`);
    else if (base.files[file] !== head.files[file]) differences.push(`changed: ${file}`);
  }
  if (base.stderr.join("\n") !== head.stderr.join("\n")) {
    differences.push("compiler output (stderr) changed:");
    for (const line of base.stderr) if (!head.stderr.includes(line)) differences.push(`  - ${line}`);
    for (const line of head.stderr) if (!base.stderr.includes(line)) differences.push(`  + ${line}`);
  }
  console.log(differences.length === 0 ? `  same     ${name}` : `  DIFFERS  ${name}\n${differences.map((d) => `           ${d}`).join("\n")}`);
  return differences.length === 0;
}

function main() {
  const options = parseArgs(process.argv.slice(2));
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-output-tree-diff-"));
  const baseCheckout = path.join(scratch, "base");
  const output = path.join(scratch, "out");
  const baseCommit = git(["rev-parse", "--short", options.base]);
  let failures = 0;
  try {
    git(["worktree", "add", "--detach", "--quiet", baseCheckout, options.base]);
    fs.symlinkSync(fs.realpathSync(path.join(root, "node_modules")), path.join(baseCheckout, "node_modules"));
    const roots = [[fs.realpathSync(baseCheckout), "<root>"], [baseCheckout, "<root>"], [fs.realpathSync(root), "<root>"], [root, "<root>"]];
    console.log(`[output-tree-diff] base ${baseCommit}, new = working tree, ${options.fixtures.length} fixture(s)`);
    for (const text of options.fixtures) {
      const spec = fixtureSpec(text);
      const fixtureOutput = path.join(output, spec.name);
      const base = compile(baseCheckout, spec, fixtureOutput, roots);
      const head = compile(root, spec, fixtureOutput, roots);
      if (options.keep) fs.writeFileSync(path.join(scratch, `${spec.name}.json`), JSON.stringify({ base, head }, null, 2));
      if (!compare(`${spec.dir} (${spec.hxml})`, base, head)) failures++;
    }
  } finally {
    spawnSync("git", ["worktree", "remove", "--force", baseCheckout], { cwd: root });
    if (options.keep) console.log(`[output-tree-diff] kept ${scratch}`);
    else fs.rmSync(scratch, { recursive: true, force: true });
  }
  if (failures > 0) {
    console.log(`[output-tree-diff] ${failures} fixture(s) differ from ${baseCommit}`);
    process.exit(1);
  }
  console.log(`[output-tree-diff] OK: every file and every compiler message equals ${baseCommit}`);
}

main();
