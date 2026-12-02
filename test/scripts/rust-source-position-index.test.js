#!/usr/bin/env node
"use strict";

// Contract for RustSourcePositionIndex (haxe_rust-bd4n): the table-based index must answer exactly what the
// obviously correct definition answers. The reference below converts a character offset to UTF-8 bytes by
// encoding the prefix, finds a character offset by searching those byte offsets, and counts lines by
// splitting the prefix on `\r\n`, `\r`, or `\n`. The test slices the production class out of
// src/reflaxe/rust/RustSourcePosition.hx and compares both in Haxe's interpreter (the compiler's own string
// semantics) over fixed edge cases and seeded random texts with line breaks, multibyte characters, and emoji.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const sourceFile = path.join(root, "src", "reflaxe", "rust", "RustSourcePosition.hx");

const source = fs.readFileSync(sourceFile, "utf8");
const marker = "private class RustSourcePositionIndex {";
const start = source.indexOf(marker);
assert(start >= 0, "find the production RustSourcePositionIndex");
// The index is the module's last declaration; fail loudly if that changes.
assert(!/^(?:private\s+)?(?:class|interface|enum|typedef|abstract)\b/m.test(source.slice(start + marker.length)),
  "RustSourcePositionIndex must stay the last declaration");
const production = source.slice(start)
  .replace(marker, "class ProductionIndex {")
  .replace(/RustUtf8ByteRange/g, "{startByte:Int, endByte:Int}")
  .replace(/RustRememberedDisplayLocation/g, "{startLine:Int, startColumn:Int, endLine:Int, endColumn:Int}")
  .replace("\tfunction displayPoint(", "\tpublic function displayPoint(")
  .replace("\tfunction byteOffset(", "\tpublic function byteOffset(");

const program = `import haxe.io.Bytes;

${production}

class ReferenceIndex {
	final content:String;
	public function new(content:String) this.content = content;
	public function byteOffset(characterOffset:Int):Int return Bytes.ofString(content.substr(0, characterOffset)).length;
	public function characterOffset(byteOffset:Int):Null<Int> {
		for (offset in 0...content.length + 1)
			if (this.byteOffset(offset) == byteOffset)
				return offset;
		return null;
	}
	public function displayPoint(characterOffset:Int):{line:Int, column:Int} {
		var lines = ~/(?:\\r\\n|\\r|\\n)/g.split(content.substr(0, characterOffset));
		return {line: lines.length, column: lines[lines.length - 1].length + 1};
	}
}

class Main {
	static function main() {
		var fixed = ["", "a", "\\r", "\\n", "\\r\\n", "a\\r\\nb", "\\r\\r\\n\\n", "\\n\\r", "\\u{1F600}\\r\\n\\u{1F600}", "é\\n€", "x\\r",
			"ascii only\\r\\nline two\\n", "\\r\\r", "\\n\\n\\r\\n", "\\r\\n\\r", "éé\\u{1F600}\\u{1F600}"];
		var alphabet = ["a", "b", " ", "\\t", "\\r", "\\n", "\\r\\n", "é", "€", "\\u{1F600}"];
		var seed = 20261130;
		function next(bound:Int):Int {
			seed = (seed * 1103515245 + 12345) & 0x7fffffff;
			// The low bits of this generator have short cycles; use the high bits.
			return (seed >>> 16) % bound;
		}
		var texts = fixed.copy();
		for (_ in 0...1000)
			texts.push([for (_ in 0...next(48)) alphabet[next(alphabet.length)]].join(""));
		var checks = 0;
		for (text in texts) {
			var production = new ProductionIndex(text);
			var reference = new ReferenceIndex(text);
			var label = haxe.Json.stringify(text);
			for (offset in 0...text.length + 1) {
				var expected = reference.displayPoint(offset);
				var actual = production.displayPoint(offset);
				if (expected.line != actual.line || expected.column != actual.column)
					throw 'displayPoint($offset) of $label: expected $expected, got $actual';
				if (reference.byteOffset(offset) != production.byteOffset(offset))
					throw 'byteOffset($offset) of $label';
				checks++;
			}
			for (byte in -1...Bytes.ofString(text).length + 2) {
				if (reference.characterOffset(byte) != production.characterOffset(byte))
					throw 'characterOffset($byte) of $label';
				checks++;
			}
		}
		Sys.println(texts.length + " texts, " + checks + " checks");
	}
}
`;

const temporary = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-source-position-"));
try {
  fs.writeFileSync(path.join(temporary, "Main.hx"), program);
  const result = spawnSync(haxe, ["-cp", temporary, "-main", "Main", "--interp"], { cwd: root, encoding: "utf8", timeout: 300_000 });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${result.stdout}${result.stderr}`);
  console.log(`[rust-source-position-index] OK (${result.stdout.trim()})`);
} finally {
  fs.rmSync(temporary, { recursive: true, force: true });
}
