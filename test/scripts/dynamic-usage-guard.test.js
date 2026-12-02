const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {spawnSync} = require('node:child_process');

// Exercise the real shell scanner in isolated repositories. An approval belongs
// to one source line, must explain its boundary, and must survive line movement.
const guard = fs.readFileSync(path.join(__dirname, '../../scripts/lint/dynamic_usage_guard.sh'));
const cases = [
  ['unapproved', 'class Probe { var value:Dynamic; }\n', false],
  ['justified', 'class Probe { var value:Dynamic; } // dynamic-usage-guard: allow upstream JSON boundary\n', true],
  ['moved', '\n\nclass Probe { var value:Dynamic; } // dynamic-usage-guard: allow upstream JSON boundary\n', true],
  ['empty reason', 'class Probe { var value:Dynamic; } // dynamic-usage-guard: allow   \n', false],
  ['string spoof', 'class Probe { var value:Dynamic; var text = "// dynamic-usage-guard: allow fake"; }\n', false],
  ['multiline string spoof', 'class Probe { static function main() { var text = "\n"; var value:Dynamic; var fake = "// dynamic-usage-guard: allow fake"; } }\n', false],
  ['interpolation string spoof', "class Probe { static function main() { var value:Dynamic; var fake = '${'// dynamic-usage-guard: allow fake'}'; } }\n", false],
  ['regex string spoof', "class Probe { static function main() { var value:Dynamic; var re = ~/\"/; var fake = \"// dynamic-usage-guard: allow fake\"; } }\n", false],
  ["approved interpolation", "class Probe { static function main() { var value:Dynamic; var text = '${{text: \"}\"}.text}'; } } // dynamic-usage-guard: allow explicit runtime test boundary\n", true],
  ["approved nested interpolation", "class Probe { static function main() { var value:Dynamic; var text = '${'${\"text\"}'}'; } } // dynamic-usage-guard: allow explicit runtime test boundary\n", true],
  ["approved regex", "class Probe { static function main() { var value:Dynamic; var re = ~/\"/; } } // dynamic-usage-guard: allow explicit runtime test boundary\n", true],
  ["escaped regex slash", "class Probe { static function main() { var value:Dynamic; var re = ~/\\/\"/; var fake = \"// dynamic-usage-guard: allow fake\"; } }\n", false],
  ['block spoof', 'class Probe { var value:Dynamic; } /* dynamic-usage-guard: allow fake */\n', false],
  ['previous line', '// dynamic-usage-guard: allow fake\nclass Probe { var value:Dynamic; }\n', false],
  ['adjacent unapproved', 'class Probe {\nvar allowed:Dynamic; // dynamic-usage-guard: allow upstream JSON boundary\nvar denied:Dynamic;\n}\n', false],
];
// Run every scratch-repository command without the variables Git exports to hooks: with GIT_DIR set
// (a linked worktree's pre-commit hook), `git init <scratch>` rewrites the real repository's shared
// config to `core.bare = true`, and the guard's `git rev-parse` would scan the real checkout.
const scratchEnvironment = {...process.env};
for (const name of ['GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY',
  'GIT_ALTERNATE_OBJECT_DIRECTORIES', 'GIT_PREFIX']) {
  delete scratchEnvironment[name];
}
for (const noRg of ['0', '1']) {
  for (const [name, source, allowed] of cases) {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'hxrust-dynamic-guard-'));
    try {
      const init = spawnSync('git', ['init', '--quiet', root], {encoding: 'utf8', env: scratchEnvironment});
      assert.equal(init.status, 0, init.stderr);
      fs.mkdirSync(path.join(root, 'scripts/lint'), {recursive: true});
      fs.mkdirSync(path.join(root, 'src'));
      fs.writeFileSync(path.join(root, 'scripts/lint/dynamic_usage_guard.sh'), guard);
      fs.writeFileSync(path.join(root, 'scripts/lint/dynamic_allowlist.txt'), '');
      fs.writeFileSync(path.join(root, 'src/Probe.hx'), source);
      const result = spawnSync('bash', [path.join(root, 'scripts/lint/dynamic_usage_guard.sh')], {
        cwd: root, encoding: 'utf8', env: {...scratchEnvironment, REFLAXE_NO_RG: noRg}, timeout: 30000,
      });
      assert.equal(result.status, allowed ? 0 : 1, `${name}, fallback=${noRg}: ${result.stdout}${result.stderr}`);
    } finally {
      fs.rmSync(root, {recursive: true, force: true});
    }
  }
}
console.log('Dynamic guard: scoped annotations, movement and spoof rejection passed.');
