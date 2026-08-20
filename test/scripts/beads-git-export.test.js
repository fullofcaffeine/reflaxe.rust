#!/usr/bin/env node

const assert = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const { execFileSync } = require('node:child_process')

const root = path.resolve(__dirname, '..', '..')
const attributes = fs.readFileSync(path.join(root, '.gitattributes'), 'utf8')
const ignore = fs.readFileSync(path.join(root, '.gitignore'), 'utf8')
const instructions = fs.readFileSync(path.join(root, 'AGENTS.md'), 'utf8')

assert.match(attributes, /^\.beads\/\*\.jsonl text eol=lf$/m)
assert.doesNotMatch(attributes, /merge=beads/)
assert.match(ignore, /^\.beads\.gate\.lock$/m)
assert.match(instructions, /pinned Beads 1\.1 client has no legacy `bd merge` Git-driver command/)

const fixture = fs.mkdtempSync(path.join(os.tmpdir(), 'haxe-rust-beads-git-export-'))

function git(args) {
  return execFileSync('git', args, { cwd: fixture, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] })
}

try {
  fs.mkdirSync(path.join(fixture, '.beads'), { recursive: true })
  fs.copyFileSync(path.join(root, '.gitattributes'), path.join(fixture, '.gitattributes'))
  const baseRows = [
    '{"id":"a","title":"base-a"}',
    '{"id":"b","title":"base-b"}',
    '{"id":"c","title":"base-c"}',
    '{"id":"d","title":"base-d"}',
    '{"id":"e","title":"base-e"}'
  ]
  fs.writeFileSync(path.join(fixture, '.beads', 'issues.jsonl'), `${baseRows.join('\n')}\n`)
  git(['init', '-q', '-b', 'main'])
  git(['config', 'user.name', 'repository maintainer'])
  git(['config', 'user.email', 'maintainer@example.invalid'])
  git(['add', '.gitattributes', '.beads/issues.jsonl'])
  git(['commit', '-q', '-m', 'base'])

  git(['switch', '-q', '-c', 'remote-change'])
  fs.writeFileSync(path.join(fixture, '.beads', 'issues.jsonl'), `${baseRows.slice(0, 4).join('\n')}\n{"id":"e","title":"remote-e"}\n`)
  git(['commit', '-qam', 'remote'])

  git(['switch', '-q', 'main'])
  fs.writeFileSync(path.join(fixture, '.beads', 'issues.jsonl'), `{"id":"a","title":"local-a"}\n${baseRows.slice(1).join('\n')}\n`)
  git(['commit', '-qam', 'local'])
  git(['config', 'merge.beads.driver', 'false'])
  git(['merge', '--no-edit', 'remote-change'])

  const merged = fs.readFileSync(path.join(fixture, '.beads', 'issues.jsonl'), 'utf8')
  assert.match(merged, /"title":"local-a"/)
  assert.match(merged, /"title":"remote-e"/)
} finally {
  fs.rmSync(fixture, { recursive: true, force: true })
}

console.log('[beads-git-export-test] OK')
