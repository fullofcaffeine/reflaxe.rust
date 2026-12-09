#!/usr/bin/env node
"use strict";

/**
 * Compile-time report (haxe_rust-jdio).
 *
 * Why: "fast compile time" is a project goal, but nothing measured it. A number is only useful when it
 * separates the phases a developer waits for: Haxe-to-Rust generation (cold, and warm through the Haxe
 * compile server after an edit), the first Cargo build, and the incremental Cargo build after an edit.
 *
 * What: for each target (hello and the particles benchmark by default; codex-hxrust's app-protocol harness,
 * about 20,000 lines of generated Rust, with `--targets all` when the sibling checkout exists) this reports
 * the median and median absolute deviation of each phase, plus the generated Rust line count. It is a
 * report: it has no thresholds until a reviewed baseline exists.
 *
 * Both edits are best cases: the Haxe edit appends a comment to the main module, and the Cargo edit appends
 * a comment to the generated main.rs. Through the compile server without other defines, every request still
 * generates Rust for the whole program (`-D reflaxe.disallow_build_cache_check`); the server saves only
 * Haxe's parsing and typing. A second server column adds `-D reflaxe_rust_incremental`
 * (docs/incremental-generation.md step 10a-4): units that did not change are not lowered again.
 *
 * How: every phase runs in a private temporary copy so edits never touch the repository. Haxe runs from the
 * copy's root, like a real project. The copy gets this checkout's lix scope so
 * `-lib reflaxe.rust` resolves to the code under test. Timings use a
 * monotonic clock around child processes. The compile server is started on a free local port and is
 * always stopped. Results go to .cache/compile-time/report.{json,md}.
 *
 * Usage: node scripts/ci/compile-time-report.js [--samples N] [--cargo-samples N] [--targets a,b|all] [--out-dir D]
 * Without --samples, each target uses its own default (5, or 3 for codex-hxrust, about 25 minutes).
 */

const fs = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = process.env.HAXE_BIN || path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const cargo = process.env.CARGO_BIN || "cargo";

function option(name, fallback) {
  const index = process.argv.indexOf(name);
  return index >= 0 && index + 1 < process.argv.length ? process.argv[index + 1] : fallback;
}

function count(name, fallback) {
  const text = option(name, fallback);
  if (text === undefined) return undefined;
  const value = Number(text);
  if (!Number.isInteger(value) || value < 1) {
    console.error(`[compile-time] ${name} must be an integer of at least 1, not ${text}`);
    process.exit(2);
  }
  return value;
}

const samplesOverride = count("--samples", undefined);
const cargoSamples = count("--cargo-samples", "3");
const outDir = path.resolve(root, option("--out-dir", ".cache/compile-time"));
const codexDir = process.env.CODEX_HXRUST_DIR || path.resolve(root, "..", "codex-hxrust");

// `dirs` are copied from `source` and become the class paths; `mainFile` receives the edits.
const allTargets = [
  { name: "hello", source: path.join(root, "examples", "hello"), dirs: ["."], main: "Main", mainFile: "Main.hx",
    defines: ["reflaxe_rust_profile=portable"] },
  { name: "particles", source: path.join(root, "test", "perf", "particles"), dirs: ["."], main: "Main", mainFile: "Main.hx",
    defines: ["reflaxe_rust_profile=portable"] },
  {
    name: "codex-hxrust",
    source: codexDir,
    dirs: ["src", "test"],
    main: "AppProtocolHarness",
    mainFile: "test/AppProtocolHarness.hx",
    // As codex-hxrust/hxml/app-protocol.hxml plus `rust_nested_modules` from codex's own library scope.
    // codex itself runs `cargo check`; this report runs `cargo build` for every target.
    defines: ["reflaxe_rust_profile=portable", "rust_crate=codex_hxrust_app_protocol", "rust_nested_modules"],
    samples: 3,
    optional: true,
    slow: true,
  },
];
const wanted = option("--targets", "");
const targets = allTargets.filter((target) => wanted === "all" || (wanted ? wanted.split(",").includes(target.name) : !target.slow));
const unknown = wanted && wanted !== "all" ? wanted.split(",").filter((name) => !allTargets.some((target) => target.name === name)) : [];
if (unknown.length > 0) {
  console.error(`[compile-time] unknown target(s): ${unknown.join(", ")}`);
  process.exit(2);
}

function run(command, args, options = {}) {
  const started = process.hrtime.bigint();
  const result = spawnSync(command, args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024, ...options });
  const ms = Number(process.hrtime.bigint() - started) / 1e6;
  if (result.error)
    throw result.error;
  if (result.status !== 0)
    throw new Error(`${command} ${args.join(" ")} failed (${result.status}):\n${(result.stdout || "") + (result.stderr || "")}`);
  return ms;
}

function stats(values) {
  const sorted = [...values].sort((a, b) => a - b);
  const median = (list) => {
    const mid = Math.floor(list.length / 2);
    return list.length % 2 === 0 ? (list[mid - 1] + list[mid]) / 2 : list[mid];
  };
  const m = median(sorted);
  return { samples: values.length, medianMs: m, madMs: median(sorted.map((value) => Math.abs(value - m)).sort((a, b) => a - b)), minMs: sorted[0], maxMs: sorted[sorted.length - 1] };
}

function rustLines(dir) {
  let total = 0;
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith(".rs")) total += fs.readFileSync(full, "utf8").split("\n").length - 1;
    }
  };
  walk(dir);
  return total;
}

function freePort() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.unref();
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
  throw new Error(`the Haxe compile server did not start on port ${port}`);
}

// The same lix scope the repository uses, with `${SCOPE_DIR}` pointing back at this checkout.
function writeRepositoryHaxeScope(dir) {
  fs.copyFileSync(path.join(root, ".haxerc"), path.join(dir, ".haxerc"));
  fs.mkdirSync(path.join(dir, "haxe_libraries"), { recursive: true });
  for (const library of fs.readdirSync(path.join(root, "haxe_libraries")).filter((name) => name.endsWith(".hxml"))) {
    const text = fs.readFileSync(path.join(root, "haxe_libraries", library), "utf8");
    fs.writeFileSync(path.join(dir, "haxe_libraries", library), text.split("${SCOPE_DIR}").join(root));
  }
}

// The running compile server, so an interrupt can stop it.
let activeServer = null;

function stopServer(server) {
  if (server.exitCode !== null || server.signalCode !== null) return Promise.resolve();
  return new Promise((resolve) => {
    const timer = setTimeout(() => {
      server.kill("SIGKILL");
      resolve();
    }, 5000);
    server.once("exit", () => {
      clearTimeout(timer);
      resolve();
    });
    server.kill("SIGTERM");
  });
}

/** Starts a compile server, then times `samples` requests, each after a comment edit of the main module. */
async function warmSamples(target, scratch, project, mainFile, haxeArgs, samples, label) {
  const port = await freePort();
  // The lix `haxe` shim serves `--wait <port>` itself and does not accept a `host:port` form.
  const serverLog = fs.openSync(path.join(scratch, `${target.name}-${label}-server.log`), "w");
  const server = spawn(haxe, ["--wait", String(port)], { cwd: project, stdio: ["ignore", serverLog, serverLog] });
  let serverError = null;
  server.on("error", (error) => {
    serverError = error;
  });
  activeServer = server;
  const warm = [];
  try {
    const connect = ["--connect", String(port)];
    // `haxe --connect ... -version` is answered by the client alone, so wait for the server's own
    // socket to accept a connection before the first compile.
    await waitForPort(port);
    if (serverError) throw serverError;
    const phase = (step, action) => {
      try {
        return action();
      } catch (error) {
        throw new Error(`${target.name} (${label}): ${step}: ${error.message}`);
      }
    };
    // The first request types everything (and, with reuse, saves every unit); the second warms the server
    // further, so both columns start from the same state.
    phase("first compile through the server", () => run(haxe, [...connect, ...haxeArgs], { cwd: project }));
    phase("second compile through the server", () => run(haxe, [...connect, ...haxeArgs], { cwd: project }));
    for (let i = 0; i < samples; i += 1) {
      fs.appendFileSync(mainFile, `\n// compile-time report ${label} edit ${i}\n`);
      warm.push(phase(`server compile after edit ${i}`, () => run(haxe, [...connect, ...haxeArgs], { cwd: project })));
    }
  } finally {
    await stopServer(server);
    activeServer = null;
    fs.closeSync(serverLog);
  }
  return warm;
}

async function measureTarget(target, scratch) {
  const samples = samplesOverride ?? target.samples ?? 5;
  const project = path.join(scratch, target.name);
  const copy = path.join(project, "src");
  const classpaths = target.dirs.map((dir) => path.join(copy, dir));
  for (const dir of target.dirs) {
    // Haxe sources only: build output and other files in the source tree are not inputs.
    fs.cpSync(path.join(target.source, dir), path.join(copy, dir), {
      recursive: true,
      filter: (from) => fs.statSync(from).isDirectory() ? !/(^|\/)(out[^/]*|generated|target|\.git)$/.test(from) : from.endsWith(".hx"),
    });
  }
  writeRepositoryHaxeScope(project);
  const mainFile = path.join(copy, target.mainFile);
  const output = path.join(scratch, target.name, "out");
  const haxeArgs = [...classpaths.flatMap((cp) => ["-cp", cp]), "-lib", "reflaxe.rust", ...target.defines.flatMap((define) => ["-D", define]), "-D", "rust_no_build",
    "-D", `rust_output=${output}`, "-main", target.main];

  const cold = [];
  for (let i = 0; i < samples; i += 1) {
    fs.rmSync(output, { recursive: true, force: true });
    cold.push(run(haxe, haxeArgs, { cwd: project }));
  }
  const generatedRustLines = rustLines(path.join(output, "src"));

  const warm = await warmSamples(target, scratch, project, mainFile, haxeArgs, samples, "plain");
  const warmIncremental = await warmSamples(target, scratch, project, mainFile, [...haxeArgs, "-D", "reflaxe_rust_incremental"], samples, "incremental");

  const cargoCold = [];
  const cargoIncremental = [];
  const targetDir = path.join(scratch, target.name, "target");
  const generatedMain = path.join(output, "src", "main.rs");
  for (let i = 0; i < cargoSamples; i += 1) {
    fs.rmSync(targetDir, { recursive: true, force: true });
    const env = { ...process.env, CARGO_TARGET_DIR: targetDir };
    cargoCold.push(run(cargo, ["build", "-q", "--manifest-path", path.join(output, "Cargo.toml")], { env }));
    fs.appendFileSync(generatedMain, `\n// compile-time report edit ${i}\n`);
    cargoIncremental.push(run(cargo, ["build", "-q", "--manifest-path", path.join(output, "Cargo.toml")], { env }));
  }
  fs.rmSync(targetDir, { recursive: true, force: true });

  return {
    target: target.name,
    samples,
    generatedRustLines,
    haxeColdGeneration: stats(cold),
    haxeWarmServerAfterEdit: stats(warm),
    haxeWarmIncrementalAfterEdit: stats(warmIncremental),
    cargoColdDebugBuild: stats(cargoCold),
    cargoIncrementalDebugBuildAfterEdit: stats(cargoIncremental),
  };
}

function markdown(report) {
  const rows = report.results.map((r) => {
    const cell = (s) => `${s.medianMs.toFixed(0)} ms ± ${s.madMs.toFixed(0)}`;
    return `| ${r.target} | ${r.samples} | ${r.generatedRustLines} | ${cell(r.haxeColdGeneration)} | ${cell(r.haxeWarmServerAfterEdit)} | `
      + `${cell(r.haxeWarmIncrementalAfterEdit)} | `
      + `${cell(r.cargoColdDebugBuild)} | ${cell(r.cargoIncrementalDebugBuildAfterEdit)} |`;
  });
  return [
    "# Compile-time report",
    "",
    `Generated ${report.generatedAt} on ${report.host}. Median ± median absolute deviation; `
      + `${report.cargoSamples} Cargo samples. Report only: no thresholds. Haxe timings include the lix \`haxe\` shim's startup.`,
    "",
    "| Target | Haxe samples | Generated Rust lines | Haxe cold generation | Haxe warm server after a comment edit | Same with incremental reuse | Cargo cold debug build | Cargo incremental after a comment edit |",
    "| --- | --- | --- | --- | --- | --- | --- | --- |",
    ...rows,
    "",
    ...report.skipped.map((s) => `Skipped ${s.target}: ${s.reason}`),
    "",
  ].join("\n");
}

async function main() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-compile-time-"));
  // An interrupted run must not leave a compile server or the scratch copies (with Cargo targets) behind.
  for (const signal of ["SIGINT", "SIGTERM"]) {
    process.once(signal, () => {
      if (activeServer) activeServer.kill("SIGTERM");
      fs.rmSync(scratch, { recursive: true, force: true });
      process.exit(signal === "SIGINT" ? 130 : 143);
    });
  }
  const report = {
    schemaVersion: 1,
    generatedAt: new Date().toISOString(),
    host: `${os.platform()}-${os.arch()} (${os.cpus().length} cpus, load ${os.loadavg()[0].toFixed(1)})`,
    cargoSamples,
    results: [],
    skipped: [],
  };
  try {
    for (const target of targets) {
      if (!fs.existsSync(target.source)) {
        if (!target.optional) throw new Error(`missing target source ${target.source}`);
        report.skipped.push({ target: target.name, reason: "sibling checkout not found" });
        continue;
      }
      process.stderr.write(`[compile-time] ${target.name}\n`);
      report.results.push(await measureTarget(target, scratch));
    }
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, "report.json"), `${JSON.stringify(report, null, 2)}\n`);
  const md = markdown(report);
  fs.writeFileSync(path.join(outDir, "report.md"), md);
  process.stdout.write(md);
}

main().catch((error) => {
  console.error(`[compile-time] ${error.message}`);
  process.exit(1);
});
