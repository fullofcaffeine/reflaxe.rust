#!/usr/bin/env node
"use strict";

// Contract: Reflaxe's type-usage tracker (vendor/reflaxe/src/reflaxe/compiler/TypeUsageTracker.hx) reports
// exactly these declarations, at these usage levels, for test/compiler/typeusage/Subject.hx. The Rust
// compiler turns the report into `usedModulePaths`, which selects runtime features, so the internal key
// the tracker uses to merge repeated references must not change what it reports. The rows are what the
// earlier key (ModuleTypeHelper.getUniqueId, which copies each declaration) reported. The fixture
// includes two import aliases that share a path (`typeusage.Subject.Couple` and
// `typeusage.sub.Other.Couple`), two classes named `Base` in modules named `Kinds`, an enum abstract
// and a module-level function.
//
// Levels are TypeUsageLevel bits: 1 expression, 2 variable type, 4 static access, 8 constructed,
// 16 function declaration, 32 variable declaration, 64 extended from.

const assert = require("node:assert/strict");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");

const expected = [
  "16|module|StdTypes.Void",
  "16|module|String",
  "16|module|typeusage.Subject",
  "1|module|Std.Class<Std>",
  "1|module|StdTypes.Float",
  "1|module|StdTypes.Int",
  "1|module|StdTypes.Null",
  "1|module|StdTypes.T",
  "1|module|StdTypes.Void",
  "1|module|String",
  "1|module|typeusage.Kinds.Base",
  "1|module|typeusage.Kinds.Class<typeusage.Kinds>",
  "1|module|typeusage.Kinds.Class<typeusage._Kinds.Kinds_Fields_>",
  "1|module|typeusage.Kinds.Color",
  "1|module|typeusage.Kinds.Enum<typeusage.Color>",
  "1|module|typeusage.Kinds.Meters",
  "1|module|typeusage.Kinds.Mode",
  "1|module|typeusage.Subject",
  "1|module|typeusage.Subject.Local",
  "1|module|typeusage.sub.Kinds.Base",
  "1|module|typeusage.sub.Other.Class<typeusage.sub.Other>",
  "1|module|typeusage.sub.Other.Couple",
  "1|type|() -> Int",
  "1|type|() -> String",
  "1|type|() -> Void",
  "1|type|() -> typeusage.Subject",
  "1|type|() -> typeusage._Kinds.Couple",
  "1|type|(s : Dynamic) -> String",
  "1|type|(value : Int) -> Int",
  "1|type|Int -> String",
  "1|type|{ right : String, left : Int }",
  "2|module|typeusage.Subject.Local",
  "32|module|StdTypes.Float",
  "32|module|StdTypes.Int",
  "32|module|StdTypes.Null",
  "32|module|StdTypes.T",
  "32|module|String",
  "32|module|typeusage.Kinds.Color",
  "32|module|typeusage.Kinds.Meters",
  "32|module|typeusage.Kinds.Mode",
  "32|module|typeusage.Subject.Couple",
  "32|module|typeusage.Subject.LocalCode",
  "32|module|typeusage.sub.Kinds.Base",
  "32|module|typeusage.sub.Other.Couple",
  "32|type|Int -> String",
  "4|module|Std",
  "4|module|typeusage.Kinds",
  "4|module|typeusage.Kinds.Kinds_Fields_",
  "4|module|typeusage.sub.Other",
  "64|module|typeusage.Kinds.Base",
  "64|module|typeusage.Kinds.Named",
  "8|module|typeusage.Subject",
  "8|module|typeusage.Subject.Local",
];

const result = spawnSync(process.execPath, [
  path.join("node_modules", "lix", "bin", "haxeshim.js"),
  "-cp", "src",
  "-cp", "std",
  "-cp", "test/compiler",
  "-lib", "reflaxe",
  "-main", "TypeUsageTrackerFixture",
  "--macro", "TypeUsageTrackerContract.run()",
  "--no-output",
], { cwd: root, encoding: "utf8", timeout: 300_000 });
assert.ifError(result.error);
assert.equal(result.status, 0, `${result.stdout}${result.stderr}`);
assert.deepEqual(result.stdout.trimEnd().split("\n"), expected, "the tracker must report the same declarations at the same levels");
console.log(`[type-usage-tracker] OK (${expected.length} entries)`);
