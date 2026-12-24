#!/usr/bin/env node
"use strict";
// Contract (haxe_rust-iuze): a body that Haxe's macro API cannot encode stops the compile with
// [HXRS-TYPED-BODY-UNREADABLE] instead of hanging, and leaves the compile server as it was.
//
// Haxe 4.3 reports "Inline function cannot be recursive" and keeps typing, and its encoder then recursed
// without end when the compiler read the enclosing body (a field, or a class's `__init__` through
// `ref.get()`). The compiler reads such bodies under a lowered OCaml stack limit. That limit is global to
// the Haxe process, so on a `haxe --wait` server a failed request must restore it: a server left at the
// lowered limit failed later valid requests with deeply nested bodies. scripts/ci/check-diagnostic-contract.sh
// covers the same fixtures in a fresh process; this test runs them on one server and compares the stack
// limit that an init macro reports before and after each.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const compileTimeoutMs = 300_000;
// An init macro accepts only constant arguments, so the report lives in a small class of its own.
const stackLimitProbe = "class StackLimitProbe {\n\tpublic static function report():Void {\n"
  + "\t\thaxe.macro.Context.warning('stack_limit=' + eval.vm.Gc.get().stack_limit, haxe.macro.Context.currentPos());\n\t}\n}\n";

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

function request(label, connect, args) {
  const result = spawnSync(haxe, [...connect, ...args], { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
  if (result.error && result.error.code === "ETIMEDOUT")
    assert.fail(`${label} did not finish within ${compileTimeoutMs / 1000} seconds`);
  assert.ifError(result.error);
  return { status: result.status, output: `${result.stdout}${result.stderr}` };
}

/** Compiles examples/hello and returns the server's OCaml stack limit, as an init macro reports it. */
function stackLimit(label, connect, output, probe) {
  const result = request(label, connect, [
    "-cp", path.join(root, "examples", "hello"),
    "-cp", probe,
    "-lib", "reflaxe.rust",
    "-D", "reflaxe_rust_profile=portable",
    "-D", "rust_codegen_only",
    "-D", `rust_output=${output}`,
    "--macro", "StackLimitProbe.report()",
    "-main", "Main",
  ]);
  assert.equal(result.status, 0, `${label}: compile failed\n${result.output}`);
  const match = /stack_limit=(\d+)/.exec(result.output);
  assert.ok(match, `${label}: no stack_limit line\n${result.output}`);
  return Number(match[1]);
}

function expectUnreadable(label, connect, fixture, output, detail) {
  const result = request(label, connect, [
    "--cwd", path.join(root, "test", "negative", fixture),
    "compile.hxml",
    "-D", "rust_codegen_only",
    "-D", `rust_output=${output}`,
  ]);
  assert.notEqual(result.status, 0, `${label}: the compile must fail\n${result.output}`);
  assert.ok(result.output.includes("Inline function cannot be recursive"), `${label}: Haxe's own error is missing\n${result.output}`);
  assert.ok(result.output.includes("[HXRS-TYPED-BODY-UNREADABLE]"), `${label}: the diagnostic is missing\n${result.output}`);
  assert.ok(result.output.includes(detail), `${label}: expected "${detail}"\n${result.output}`);
}

async function main() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "reflaxe-rust-typed-body-bound-"));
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
    const hello = path.join(scratch, "hello");
    const probe = path.join(scratch, "probe");
    fs.mkdirSync(probe);
    fs.writeFileSync(path.join(probe, "StackLimitProbe.hx"), stackLimitProbe);
    const before = stackLimit("first request", connect, hello, probe);
    // The Linux Haxe build is made with OCaml 4, which has no stack limit of its own and reports 0. There the
    // system stack overflows and the compiler reports it the same way.
    assert.ok(before === 0 || before > 262144, `the server's stack limit (${before} words) must be above the bounded-read limit`);

    expectUnreadable("field body request", connect, "recursive_inline_local", path.join(scratch, "field"), "the typed body of `main`");
    assert.equal(stackLimit("request after the field body failure", connect, hello, probe), before,
      "a failed request must restore the server's stack limit");

    expectUnreadable("static initializer request", connect, "recursive_inline_local_init", path.join(scratch, "init"),
      "the typed declaration of class `Main`");
    assert.equal(stackLimit("request after the static initializer failure", connect, hello, probe), before,
      "a failed request must restore the server's stack limit");

    console.log(`[typed-body-bound] OK (both fixtures fail with the diagnostic on one server; stack limit stays ${before} words)`);
  } finally {
    server.kill("SIGTERM");
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
