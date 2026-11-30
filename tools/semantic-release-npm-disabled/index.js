/**
 * Why: semantic-release hard-depends on @semantic-release/npm, which installs a
 * complete copy of npm with its own bundled dependencies. reflaxe.rust never
 * publishes to npm (release.config.js lists only Haxelib plugins), so that
 * plugin is never loaded, yet its bundled npm made `npm audit` report dozens of
 * advisories that no project change could fix.
 *
 * What: package.json maps @semantic-release/npm to this placeholder through a
 * root devDependency plus an `overrides` reference, so the real plugin and its
 * bundled npm are not installed at all.
 *
 * How: loading this module is always a configuration error. If a future release
 * configuration adds the npm plugin, the release fails here instead of silently
 * running a plugin that was never reviewed for this project.
 */
throw new Error(
  'npm publishing is disabled in reflaxe.rust: @semantic-release/npm is replaced by ' +
    'tools/semantic-release-npm-disabled (see docs/release.md)'
)
