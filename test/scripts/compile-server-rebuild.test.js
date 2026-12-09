#!/usr/bin/env node
"use strict";

// Contract: generation through the Haxe compile server (`haxe --wait` / `--connect`) writes the same crate
// as a cold compile, on every request. Reflaxe's default server cache re-lowers only the classes Haxe
// re-typed and keeps earlier output for the rest. This target's output and checks cover the whole crate
// (the crate root's `mod` list, Cargo.toml, the check that every saved Dynamic decision was used), so a
// partial rebuild fails ("saved Dynamic crossing ... was never consumed") or leaves stale crate-wide files.
// The library's hxml files set `-D reflaxe.disallow_build_cache_check`, and RustCompiler.filterTypes turns
// the partial rebuild off for projects whose hand-copied hxml lacks that define.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const compileTimeoutMs = 300_000;

function freePort() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      server.close(() => resolve(port));
    });
  });
}

async function waitForPort(port) {
  for (let attempt = 0; attempt < 300; attempt += 1) {
    const accepted = await new Promise((resolve) => {
      const socket = net.createConnection({ host: "127.0.0.1", port }, () => {
        socket.end();
        resolve(true);
      });
      socket.on("error", () => resolve(false));
    });
    if (accepted) return;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`compile server did not start on port ${port}`);
}

/** Every generated file by relative path; `_GeneratedFiles.json` without its per-request `id` counter. */
function outputTree(dir) {
  const files = {};
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      const relative = path.relative(dir, full);
      if (entry.isDirectory()) walk(full);
      else if (entry.name === "_GeneratedFiles.json") {
        const manifest = JSON.parse(fs.readFileSync(full, "utf8"));
        delete manifest.id;
        files[relative] = JSON.stringify(manifest);
      } else files[relative] = fs.readFileSync(full, "utf8");
    }
  };
  walk(dir);
  return files;
}

function compile(label, source, output, connect) {
  const args = [...connect, "-cp", source, "-lib", "reflaxe.rust", "-D", "rust_no_build", "-D", `rust_output=${output}`, "-main", "Main"];
  const result = spawnSync(haxe, args, { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
  return outputTree(output);
}

async function main() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-compile-server-"));
  const source = path.join(scratch, "src");
  const output = path.join(scratch, "out");
  fs.mkdirSync(source);
  const mainFile = path.join(source, "Main.hx");
  fs.writeFileSync(mainFile, 'class Main {\n\tstatic function main() {\n\t\ttrace("hi");\n\t\tSys.println("there");\n\t}\n}\n');
  // The lix `haxe` shim serves `--wait <port>` itself and only accepts a bare port.
  const port = await freePort();
  const server = spawn(haxe, ["--wait", String(port)], { cwd: root, stdio: "ignore" });
  const stopOnSignal = (signal) => {
    server.kill("SIGTERM");
    fs.rmSync(scratch, { recursive: true, force: true });
    process.exit(signal === "SIGINT" ? 130 : 143);
  };
  process.once("SIGINT", stopOnSignal);
  process.once("SIGTERM", stopOnSignal);
  try {
    await waitForPort(port);
    const connect = ["--connect", String(port)];
    const first = compile("first request", source, output, connect);
    compile("repeated request without edits", source, output, connect);
    const third = compile("third request without edits", source, output, connect);
    assert.deepEqual(third, first, "a repeated request must write the same crate");
    assert.deepEqual(compile("cold compile", source, path.join(scratch, "cold-1"), []), first, "a server request must write what a cold compile writes");

    fs.writeFileSync(mainFile, 'class Main {\n\tstatic function main() {\n\t\ttrace("hi");\n\t\tvar counts = new haxe.ds.StringMap<Int>();\n'
      + '\t\tcounts.set("a", 1);\n\t\tSys.println(counts.get("a"));\n\t}\n}\n');
    const edited = compile("request after an edit that needs a new framework module", source, output, connect);
    assert.match(edited["src/main.rs"], /\bmod haxe_ds_string_map;/, "the crate root must declare the module the edit started using");
    assert.deepEqual(compile("cold compile after the edit", source, path.join(scratch, "cold-2"), []), edited,
      "after an edit, a server request must write what a cold compile writes");

    // The source map's digest cache through real compiles: the output iterator encodes each file on its
    // own (step 8d-2). After an edit only changed files are hashed, and a repeated request hashes none.
    // This runs before the probe below, whose different class path makes the server share macro state
    // in a way that hides the counter from this hook.
    const realDigests = (label) => {
      const result = spawnSync(haxe, [...connect, "-cp", source, "-cp", "test/compiler", "-lib", "reflaxe.rust", "-D", "rust_no_build",
        "-D", `rust_output=${output}`, "-main", "Main", "--macro", "RustSourceMapContract.printDigestsComputedAfterGenerate()"],
        { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
      assert.ifError(result.error);
      assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
      const match = /digests-computed=(\d+)/.exec(result.stdout);
      assert.ok(match, `${label} must print the digest count; got:\n${result.stdout}`);
      return { count: Number(match[1]), stdout: result.stdout };
    };
    fs.writeFileSync(mainFile, 'class Main {\n\tstatic function main() {\n\t\ttrace("digests");\n\t}\n}\n');
    const afterEdit = realDigests("real digest request after an edit");
    assert.ok(afterEdit.count >= 1, `a request after an edit must hash the changed file; got:\n${afterEdit.stdout}`);
    const repeated = realDigests("repeated real digest request");
    assert.equal(repeated.count, 0, `a repeated real request must reuse every generated file's digest (haxe_rust-8xlv); got:\n${repeated.stdout}`);
    // Haxe runs every macro static initializer again on each server request unless the field is
    // `@:persistent`. The source map's digest cache must survive, or each request hashes every file again.
    const digestProbe = (label) => {
      const result = spawnSync(haxe, [...connect, "-cp", "src", "-cp", "test/compiler",
        "--macro", "RustSourceMapContract.printDigestsComputedForFixedFile()", "--no-output"],
        { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
      assert.ifError(result.error);
      assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
      return result.stdout.trim();
    };
    assert.equal(digestProbe("first digest probe"), "digests-computed=1", "the first request must hash the new file");
    assert.equal(digestProbe("second digest probe"), "digests-computed=0",
      "a later request must reuse the digest of a generated file whose bytes did not change (haxe_rust-8xlv)");

    console.log("[compile-server-rebuild] OK");
  } finally {
    server.kill("SIGTERM");
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
