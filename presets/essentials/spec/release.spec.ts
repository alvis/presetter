import { execFileSync, spawnSync } from 'node:child_process';
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, join } from 'node:path';

import { resolvePreset, resolveScripts } from 'presetter';
import { describe, expect, it } from 'vitest';

import preset from '#index';

import type { ProjectContext } from '@presetter/types';

/** how a release:pr run ended */
interface ReleaseRun {
  /** the exit code of the script */
  status: number | null;
  /** what the script wrote to stderr */
  stderr: string;
}

const context = {
  isRepoRoot: true,
  relativeProjectRoot: '.',
  relativeRepoRoot: '.',
  repoRoot: '/path/to/project',
  projectRoot: '/path/to/project',
  packageJson: {},
} satisfies ProjectContext;

const { scripts } = await resolveScripts(
  await resolvePreset(preset, context),
  context,
);

const RELEASE_PR = scripts['release:pr']!;

const PR_LIST =
  'pr list --head releases/next --state open --json number,isCrossRepository --jq map(select(.isCrossRepository|not))[0].number // empty';

const SUCCEEDED = { status: 0, stderr: expect.any(String) };

// each case spawns dozens of git processes, which Windows runners take well over the default 5s to finish
describe('cmd:release:pr', { timeout: 60_000 }, () => {
  describe('release', () => {
    it('should push a release commit holding every prepared change to releases/next and open a Release PR', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root)).toEqual(SUCCEEDED);
        expect(
          git(root, 'remote.git', 'log', '-1', '--format=%s', 'releases/next'),
        ).toBe('chore(release): publish v1.2.0');
        expect(git(root, 'remote.git', 'rev-parse', 'releases/next~1')).toBe(
          git(root, 'remote.git', 'rev-parse', 'trunk'),
        );
        expect(
          JSON.parse(
            git(root, 'remote.git', 'show', 'releases/next:package.json'),
          ),
        ).toEqual({ name: 'app', version: '1.2.0' });
        expect(
          ['releases/next:version.txt', 'releases/next:notes/v1.2.0.md'].map(
            (object) => git(root, 'remote.git', 'show', object),
          ),
        ).toEqual(['1.2.0', '1.2.0']);
        expect(readLog(root, 'gh.log')).toEqual([
          'auth status',
          PR_LIST,
          expect.stringMatching(
            /^pr create --base trunk --head releases\/next --title chore\(release\): publish v1\.2\.0 --body-file \S+$/,
          ),
        ]);
        expect(git(root, 'project', 'symbolic-ref', '--short', 'HEAD')).toBe(
          'feature',
        );
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should format every file the release stages with lint:prettier before it commits, leaving out a removed file', () => {
      const root = createReleaseRepo('trunk');

      try {
        writeFileSync(join(root, 'project/legacy.txt'), 'legacy\n');
        git(root, 'project', 'add', 'legacy.txt');
        git(root, 'project', 'commit', '-q', '-m', 'chore: add a legacy file');
        git(root, 'project', 'push', '-q', 'origin', 'HEAD:trunk');

        expect(
          runReleasePr(root, { env: { PREPARE_REMOVE: 'legacy.txt' } }),
        ).toEqual(SUCCEEDED);
        expect(readLog(root, 'presetter.log').at(-1)).toBe(
          '|run lint:prettier -- CHANGELOG.md notes/v1.2.0.md package.json version.txt',
        );
        expect(
          git(root, 'remote.git', 'show', 'releases/next:CHANGELOG.md'),
        ).toBe('- feat: initial');
        expect(
          git(root, 'remote.git', 'ls-tree', '--name-only', 'releases/next'),
        ).not.toContain('legacy.txt');
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should fill the Release PR with the release note of the new version and remove the body file afterwards', () => {
      const root = createReleaseRepo('trunk');

      try {
        git(
          root,
          'project',
          'commit',
          '-q',
          '--allow-empty',
          '-m',
          'feat!: drop the legacy API',
        );
        git(root, 'project', 'push', '-q', 'origin', 'HEAD:trunk');

        expect(runReleasePr(root)).toEqual(SUCCEEDED);
        expect(readFileSync(join(root, 'body.md'), 'utf8')).toBe(
          [
            'Prepares v1.2.0: sets each released package to 1.2.0 and updates the changelog.',
            '',
            '**To publish:** squash-merge this PR, keeping its title, so a publish workflow that runs on push publishes it; otherwise, publish a GitHub release tagged `v1.2.0` on the merged commit.',
            '',
            '### Regenerated',
            '- feat!: drop the legacy API',
            '- feat: initial',
            '',
          ].join('\n'),
        );
        expect(existsSync(readLog(root, 'body-path.log')[0]!)).toBe(false);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should regenerate the configuration from the default branch before it writes the release note and the changelog', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root)).toEqual(SUCCEEDED);
        expect(readLog(root, 'calls.log')).toEqual([
          'presetter bootstrap',
          expect.stringMatching(
            /^git-cliff --config \S+\/cliff\.yaml --bumped-version$/,
          ),
          expect.stringMatching(
            /^git-cliff --config \S+\/cliff\.yaml --unreleased --tag v1\.2\.0 --strip all$/,
          ),
          'presetter run release:changelog --',
          'presetter run release:prepare',
          'presetter run lint:prettier -- CHANGELOG.md notes/v1.2.0.md package.json version.txt',
        ]);
        expect(readFileSync(join(root, 'body.md'), 'utf8')).not.toContain(
          'Stale',
        );
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should cut a release note over the PR body limit and point to CHANGELOG.md', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { env: { BIG_NOTES: '1' } })).toEqual(
          SUCCEEDED,
        );

        const body = readFileSync(join(root, 'body.md'), 'utf8');

        expect(body.length).toBeLessThanOrEqual(65_536);
        expect(body).toContain('- change 0000, long enough to fill the line\n');
        expect(body).not.toContain('- change 1999');
        expect(body).toMatch(/\n\n.+CHANGELOG\.md for the rest\._\n$/);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should suffix the version with the phase and pass the remaining arguments to release:changelog', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { args: 'alpha.0 --ignore e2e' })).toEqual(
          SUCCEEDED,
        );
        expect(
          git(root, 'remote.git', 'log', '-1', '--format=%s', 'releases/next'),
        ).toBe('chore(release): publish v1.2.0-alpha.0');
        expect(readLog(root, 'presetter.log')).toEqual([
          '|bootstrap',
          '1.2.0-alpha.0|run release:changelog -- --ignore e2e',
          '1.2.0-alpha.0|run release:prepare',
          '|run lint:prettier -- CHANGELOG.md notes/v1.2.0-alpha.0.md package.json version.txt',
        ]);
        expect(readLog(root, 'gh.log')[2]).toMatch(
          /^pr create --base trunk --head releases\/next --title chore\(release\): publish v1\.2\.0-alpha\.0 --body-file /,
        );
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should pass VERSION to release:changelog and release:prepare but not to git push, its hooks or gh', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { args: 'alpha.0' })).toEqual(SUCCEEDED);
        expect(readLog(root, 'presetter.log')).toEqual([
          '|bootstrap',
          '1.2.0-alpha.0|run release:changelog --',
          '1.2.0-alpha.0|run release:prepare',
          '|run lint:prettier -- CHANGELOG.md notes/v1.2.0-alpha.0.md package.json version.txt',
        ]);
        expect(readLog(root, 'env.log')).toEqual([
          'gh auth status|unset|unset',
          'pre-push|unset|unset',
          'gh pr list|unset|unset',
          'gh pr create|unset|unset',
        ]);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it.each([
      { args: '10.0.0', version: '10.0.0' },
      { args: 'v10.0.0', version: '10.0.0' },
      { args: '10.1.0-beta.2', version: '10.1.0-beta.2' },
      { args: 'v10.0.0-rc.0', version: '10.0.0-rc.0' },
    ])(
      'should release $args as $version instead of the bumped version',
      ({ args, version }) => {
        const root = createReleaseRepo('trunk');

        try {
          expect(runReleasePr(root, { args: `${args} --ignore e2e` })).toEqual(
            SUCCEEDED,
          );
          expect(
            git(
              root,
              'remote.git',
              'log',
              '-1',
              '--format=%s',
              'releases/next',
            ),
          ).toBe(`chore(release): publish v${version}`);
          expect(readLog(root, 'presetter.log')).toEqual([
            '|bootstrap',
            `${version}|run release:changelog -- --ignore e2e`,
            `${version}|run release:prepare`,
            `|run lint:prettier -- CHANGELOG.md notes/v${version}.md package.json version.txt`,
          ]);
          expect(readLog(root, 'gh.log')[2]).toContain(
            `pr create --base trunk --head releases/next --title chore(release): publish v${version} --body-file `,
          );
          expect(readLog(root, 'body.md')[0]).toBe(
            `Prepares v${version}: sets each released package to ${version} and updates the changelog.`,
          );
        } finally {
          rmSync(root, { force: true, recursive: true });
        }
      },
    );

    it('should replace the release commit and retitle the open Release PR on a rerun', () => {
      const root = createReleaseRepo('trunk');

      try {
        runReleasePr(root);

        expect(runReleasePr(root, { env: { OPEN_PR: '7' } })).toEqual(
          SUCCEEDED,
        );
        expect(git(root, 'remote.git', 'rev-parse', 'releases/next~1')).toBe(
          git(root, 'remote.git', 'rev-parse', 'trunk'),
        );
        expect(readLog(root, 'gh.log').slice(3)).toEqual([
          'auth status',
          PR_LIST,
          expect.stringMatching(
            /^pr edit 7 --title chore\(release\): publish v1\.2\.0 --body-file /,
          ),
        ]);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should take main as the base when origin names no default branch', () => {
      const root = createReleaseRepo();

      try {
        expect(runReleasePr(root)).toEqual(SUCCEEDED);
        expect(git(root, 'remote.git', 'rev-parse', 'releases/next~1')).toBe(
          git(root, 'remote.git', 'rev-parse', 'main'),
        );
        expect(readLog(root, 'gh.log')[2]).toMatch(/^pr create --base main /);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should return to a detached HEAD it started from', () => {
      const root = createReleaseRepo('trunk');

      try {
        git(root, 'project', 'switch', '-q', '--detach', 'trunk');
        const start = git(root, 'project', 'rev-parse', 'HEAD');

        expect(runReleasePr(root)).toEqual(SUCCEEDED);
        expect([
          git(root, 'project', 'branch', '--show-current'),
          git(root, 'project', 'rev-parse', 'HEAD'),
        ]).toEqual(['', start]);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });
  });

  describe('refusals', () => {
    it('should refuse a modified tracked file and leave it as it is', () => {
      const root = createReleaseRepo('trunk');

      try {
        writeFileSync(join(root, 'project/version.txt'), 'dirty\n');

        expect(runReleasePr(root)).toEqual({
          status: 1,
          stderr: expect.stringContaining('clean working tree'),
        });
        expect(readFileSync(join(root, 'project/version.txt'), 'utf8')).toBe(
          'dirty\n',
        );
        expect(hasReleaseBranch(root)).toBe(false);
        expect(existsSync(join(root, 'presetter.log'))).toBe(false);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should refuse an untracked file and leave it as it is', () => {
      const root = createReleaseRepo('trunk');
      const untracked = join(root, 'project/packages/new/package.json');

      try {
        mkdirSync(join(untracked, '..'), { recursive: true });
        writeFileSync(untracked, '{ "name": "new", "version": "0.0.0" }\n');

        expect(runReleasePr(root)).toEqual({
          status: 1,
          stderr: expect.stringContaining('clean working tree'),
        });
        expect(readFileSync(untracked, 'utf8')).toBe(
          '{ "name": "new", "version": "0.0.0" }\n',
        );
        expect(hasReleaseBranch(root)).toBe(false);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should refuse to start from releases/next, which it resets', () => {
      const root = createReleaseRepo('trunk');

      try {
        git(root, 'project', 'switch', '-q', '-c', 'releases/next');

        expect(runReleasePr(root)).toEqual({
          status: 1,
          stderr: expect.stringContaining('releases/next'),
        });
        expect(hasReleaseBranch(root)).toBe(false);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should refuse to run below the repository root', () => {
      const root = createReleaseRepo('trunk');

      try {
        mkdirSync(join(root, 'project/sub'));

        expect(runReleasePr(root, { cwd: 'project/sub' })).toEqual({
          status: 1,
          stderr: expect.stringContaining('repository root'),
        });
        expect(hasReleaseBranch(root)).toBe(false);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should refuse a phase holding anything but letters, digits, dots and hyphens', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { args: 'beta_1' })).toEqual({
          status: 1,
          stderr: expect.stringContaining('phase'),
        });
        expect(hasReleaseBranch(root)).toBe(false);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it.each([
      '1.2.3+build.1',
      '01.2.3',
      '1.2.3.4',
      '1.2.3-',
      '1.2.3-rc..0',
      '1.2.3-rc.01',
      '1.2.3-rc_0',
      'v1.2.3rc0',
    ])('should refuse the malformed version %s', (version) => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { args: version })).toEqual({
          status: 1,
          stderr: `release:pr: the version "${version}" is not a semantic version such as 2.1.0 or v2.1.0-rc.0, and build metadata (+...) is not supported\n`,
        });
        expect(hasReleaseBranch(root)).toBe(false);
        expect(existsSync(join(root, 'gh.log'))).toBe(false);
        expect(existsSync(join(root, 'presetter.log'))).toBe(false);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should refuse to start when gh is not signed in', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { env: { GH_AUTH_EXIT: '1' } })).toEqual({
          status: 1,
          stderr: expect.stringContaining('gh auth login'),
        });
        expect(hasReleaseBranch(root)).toBe(false);
        expect(git(root, 'project', 'symbolic-ref', '--short', 'HEAD')).toBe(
          'feature',
        );
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should refuse a version already tagged on origin and return to the previous branch', () => {
      const root = createReleaseRepo('trunk');

      try {
        git(root, 'project', 'tag', 'v1.2.0');
        git(root, 'project', 'push', '-q', 'origin', 'v1.2.0');

        expect(runReleasePr(root)).toEqual({
          status: 1,
          stderr: expect.stringContaining('v1.2.0 is already tagged'),
        });
        expect(hasReleaseBranch(root)).toBe(false);
        expect(readLog(root, 'presetter.log')).toEqual(['|bootstrap']);
        expect(git(root, 'project', 'symbolic-ref', '--short', 'HEAD')).toBe(
          'feature',
        );
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should refuse an explicit version already tagged on origin and return to the previous branch', () => {
      const root = createReleaseRepo('trunk');

      try {
        git(root, 'project', 'tag', 'v2.0.0-rc.0');
        git(root, 'project', 'push', '-q', 'origin', 'v2.0.0-rc.0');

        expect(runReleasePr(root, { args: 'v2.0.0-rc.0' })).toEqual({
          status: 1,
          stderr: expect.stringContaining('v2.0.0-rc.0 is already tagged'),
        });
        expect(hasReleaseBranch(root)).toBe(false);
        expect(readLog(root, 'presetter.log')).toEqual(['|bootstrap']);
        expect(git(root, 'project', 'symbolic-ref', '--short', 'HEAD')).toBe(
          'feature',
        );
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });
  });

  describe('failures', () => {
    it.each([
      { change: 'a tracked file', path: 'version.txt' },
      { change: 'an untracked file', path: 'tsconfig.json' },
    ])(
      'should refuse to release when presetter bootstrap changes $change and return to a clean previous branch',
      ({ path }) => {
        const root = createReleaseRepo('trunk');

        try {
          expect(
            runReleasePr(root, { env: { BOOTSTRAP_DIRTY: path } }),
          ).toEqual({
            status: 1,
            stderr: expect.stringContaining(
              'release:pr: presetter bootstrap changed the files above, so commit its regenerated output on trunk first\n',
            ),
          });
          expect(hasReleaseBranch(root)).toBe(false);
          expect(readLog(root, 'presetter.log')).toEqual(['|bootstrap']);
          expect([
            git(root, 'project', 'symbolic-ref', '--short', 'HEAD'),
            git(root, 'project', 'status', '--porcelain'),
          ]).toEqual(['feature', '']);
        } finally {
          rmSync(root, { force: true, recursive: true });
        }
      },
    );

    it('should fail without pushing and return to a clean previous branch when release:prepare fails', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { env: { PREPARE_EXIT: '3' } })).toEqual({
          status: 3,
          stderr: expect.any(String),
        });
        expect(hasReleaseBranch(root)).toBe(false);
        expect(readLog(root, 'gh.log')).toEqual(['auth status']);
        expect([
          git(root, 'project', 'symbolic-ref', '--short', 'HEAD'),
          git(root, 'project', 'status', '--porcelain'),
        ]).toEqual(['feature', '']);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should fail without pushing and return to a clean previous branch when lint:prettier fails', () => {
      const root = createReleaseRepo('trunk');

      try {
        const { status } = runReleasePr(root, { env: { LINT_EXIT: '2' } });

        expect(status).not.toBe(0);
        expect(hasReleaseBranch(root)).toBe(false);
        expect(readLog(root, 'gh.log')).toEqual(['auth status']);
        expect([
          git(root, 'project', 'symbolic-ref', '--short', 'HEAD'),
          git(root, 'project', 'status', '--porcelain'),
        ]).toEqual(['feature', '']);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should fail and return to the previous branch when gh cannot open the Release PR after the push', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { env: { GH_CREATE_EXIT: '4' } })).toEqual({
          status: 4,
          stderr: expect.any(String),
        });
        expect(hasReleaseBranch(root)).toBe(true);
        expect(existsSync(readLog(root, 'body-path.log')[0]!)).toBe(false);
        expect([
          git(root, 'project', 'symbolic-ref', '--short', 'HEAD'),
          git(root, 'project', 'status', '--porcelain'),
        ]).toEqual(['feature', '']);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });

    it('should exit with 130 without pushing and return to a clean previous branch when interrupted during release:prepare', () => {
      const root = createReleaseRepo('trunk');

      try {
        expect(runReleasePr(root, { env: { PREPARE_SIGNAL: 'INT' } })).toEqual({
          status: 130,
          stderr: expect.any(String),
        });
        expect(hasReleaseBranch(root)).toBe(false);
        expect([
          git(root, 'project', 'symbolic-ref', '--short', 'HEAD'),
          git(root, 'project', 'status', '--porcelain'),
        ]).toEqual(['feature', '']);
      } finally {
        rmSync(root, { force: true, recursive: true });
      }
    });
  });
});

/**
 * create a scratch project on a `feature` branch with a bare `origin`, stubs of git-cliff, presetter and gh, and a pre-push hook; the hook and the gh stub log whether VERSION and PRERELEASE reach them
 * @param defaultBranch the default branch origin's HEAD names, or none to leave origin's HEAD unborn and work on main
 * @returns the scratch root holding `project`, `remote.git`, the stubs in `bin` and their logs
 */
function createReleaseRepo(defaultBranch?: string): string {
  const root = mkdtempSync(join(tmpdir(), 'presetter-release-pr-'));
  const branch = defaultBranch ?? 'main';

  writeFileSync(join(root, 'gitconfig'), '');
  // print the bumped version, or the release notes: the heading the config holds, then every commit subject
  writeExecutable(join(root, 'bin/git-cliff'), [
    '#!/bin/sh',
    String.raw`printf "git-cliff %s\n" "$*" >> "$LOGS/calls.log"`,
    'case " $* " in *" --bumped-version "*) echo v1.2.0; exit 0;; esac',
    String.raw`[ -z "$BIG_NOTES" ] || { awk "BEGIN { for (i = 0; i < 2000; i++) printf \"- change %04d, long enough to fill the line\\n\", i }"; exit 0; }`,
    'cat "$2"',
    'git log --format="- %s"',
  ]);
  // stand in for presetter: bootstrap regenerates the root cliff.yaml and, when asked, dirties a file
  writeExecutable(join(root, 'bin/presetter'), [
    '#!/bin/sh',
    String.raw`printf "%s|%s\n" "$VERSION" "$*" >> "$LOGS/presetter.log"`,
    String.raw`printf "presetter %s\n" "$*" >> "$LOGS/calls.log"`,
    'case "$1" in bootstrap)',
    String.raw`  printf "%s\n" "### Regenerated" > cliff.yaml`,
    String.raw`  [ -z "$BOOTSTRAP_DIRTY" ] || printf "%s\n" regenerated > "$BOOTSTRAP_DIRTY"`,
    '  exit 0;;',
    'esac',
    'case "$2" in',
    '  release:changelog)',
    String.raw`    printf '{ "name": "app", "version": "%s" }\n' "$VERSION" > package.json`,
    String.raw`    printf "%s\n" "* feat: initial" > CHANGELOG.md;;`,
    '  release:prepare)',
    '    [ -z "$PREPARE_SIGNAL" ] || kill -"$PREPARE_SIGNAL" "$PPID"',
    '    [ -z "$PREPARE_EXIT" ] || exit "$PREPARE_EXIT"',
    '    [ -z "$PREPARE_REMOVE" ] || rm "$PREPARE_REMOVE"',
    String.raw`    printf "%s\n" "$VERSION" > version.txt`,
    String.raw`    mkdir -p notes && printf "%s\n" "$VERSION" > "notes/v$VERSION.md";;`,
    // format as prettier does: a list item takes a hyphen
    '  lint:prettier)',
    '    [ -z "$LINT_EXIT" ] || exit "$LINT_EXIT"',
    '    shift 3',
    String.raw`    for file; do sed "s/^\* /- /" "$file" > "$file.formatted" && mv "$file.formatted" "$file"; done;;`,
    'esac',
  ]);
  writeExecutable(join(root, 'bin/gh'), [
    '#!/bin/sh',
    String.raw`printf "%s\n" "$*" >> "$LOGS/gh.log"`,
    String.raw`printf "gh %s %s|%s|%s\n" "$1" "$2" "$(printenv VERSION || echo unset)" "$(printenv PRERELEASE || echo unset)" >> "$LOGS/env.log"`,
    // keep the body file, which release:pr removes when it ends, and where it was
    String.raw`previous=""; for arg; do if [ "$previous" = --body-file ]; then printf "%s\n" "$arg" > "$LOGS/body-path.log"; cat "$arg" > "$LOGS/body.md"; fi; previous="$arg"; done`,
    'case "$1 $2" in',
    '  "auth status") [ -z "$GH_AUTH_EXIT" ] || exit "$GH_AUTH_EXIT";;',
    String.raw`  "pr list") printf "%s\n" "$OPEN_PR";;`,
    '  "pr create") [ -z "$GH_CREATE_EXIT" ] || exit "$GH_CREATE_EXIT";;',
    'esac',
  ]);

  mkdirSync(join(root, 'project'));
  writeFileSync(
    join(root, 'project/package.json'),
    '{ "name": "app", "version": "1.0.0" }\n',
  );
  writeFileSync(join(root, 'project/version.txt'), '1.0.0\n');
  // the generated changelog configuration, ignored as presetter's gitignore does, left from an older bootstrap
  writeFileSync(join(root, 'project/.gitignore'), '/cliff.yaml\n');
  writeFileSync(join(root, 'project/cliff.yaml'), '### Stale\n');
  if (defaultBranch) {
    git(root, '.', 'init', '-q', '--bare', '-b', defaultBranch, 'remote.git');
  } else {
    git(root, '.', 'init', '-q', '--bare', 'remote.git');
  }
  git(root, 'project', 'init', '-q', '-b', branch);
  git(root, 'project', 'add', '.');
  git(root, 'project', 'commit', '-q', '-m', 'feat: initial');
  git(root, 'project', 'remote', 'add', 'origin', '../remote.git');
  git(root, 'project', 'push', '-q', 'origin', branch);
  git(root, 'project', 'switch', '-q', '-c', 'feature');
  writeExecutable(join(root, 'project/.git/hooks/pre-push'), [
    '#!/bin/sh',
    String.raw`printf "pre-push|%s|%s\n" "$(printenv VERSION || echo unset)" "$(printenv PRERELEASE || echo unset)" >> "$LOGS/env.log"`,
  ]);

  return root;
}

/**
 * run release:pr in the scratch project as presetter does, appending the arguments to the script
 * @param root the scratch root
 * @param options how to run it
 * @param options.env extra variables steering the stubs
 * @param options.args the arguments given to release:pr
 * @param options.cwd where to run it, relative to the scratch root
 * @returns the exit code and stderr of the run
 */
function runReleasePr(
  root: string,
  options: { env?: Record<string, string>; args?: string; cwd?: string } = {},
): ReleaseRun {
  const { env = {}, args = '', cwd = 'project' } = options;
  // eslint-disable-next-line sonarjs/no-os-command-from-path -- intentional test stubbing via a self-created temp bin
  const { status, stderr } = spawnSync('sh', ['-c', `${RELEASE_PR} ${args}`], {
    cwd: join(root, cwd),
    env: { ...createEnv(root), ...env },
    encoding: 'utf8',
  });

  return { status, stderr };
}

/**
 * run git in the scratch root, isolated from the caller's git configuration
 * @param root the scratch root
 * @param cwd where to run git, relative to the scratch root
 * @param args the git arguments
 * @returns the trimmed output
 */
function git(root: string, cwd: string, ...args: string[]): string {
  // eslint-disable-next-line sonarjs/no-os-command-from-path -- git is a prerequisite of the scripts under test
  return execFileSync('git', args, {
    cwd: join(root, cwd),
    env: createEnv(root),
    encoding: 'utf8',
    stdio: 'pipe',
  }).trim();
}

/**
 * create the environment of a scratch run: the stubs first on PATH and none of the caller's git configuration, git variables or release variables (VERSION, PRERELEASE)
 * @param root the scratch root
 * @returns the environment
 */
function createEnv(root: string): NodeJS.ProcessEnv {
  const inherited = Object.entries(process.env).filter(
    ([key]) =>
      !key.startsWith('GIT_') &&
      !['PATH', 'VERSION', 'PRERELEASE'].includes(key.toUpperCase()),
  );

  return {
    ...Object.fromEntries(inherited),
    PATH: [join(root, 'bin'), process.env.PATH].join(delimiter),
    LOGS: root,
    GIT_CONFIG_GLOBAL: join(root, 'gitconfig'),
    GIT_CONFIG_NOSYSTEM: '1',
    GIT_AUTHOR_NAME: 'test',
    GIT_AUTHOR_EMAIL: 'test@example.com',
    GIT_COMMITTER_NAME: 'test',
    GIT_COMMITTER_EMAIL: 'test@example.com',
  };
}

function hasReleaseBranch(root: string): boolean {
  return git(root, 'remote.git', 'branch', '--list', 'releases/next') !== '';
}

function readLog(root: string, name: string): string[] {
  return readFileSync(join(root, name), 'utf8').trim().split('\n');
}

function writeExecutable(path: string, lines: string[]): void {
  mkdirSync(join(path, '..'), { recursive: true });
  writeFileSync(path, `${lines.join('\n')}\n`);
  chmodSync(path, 0o755);
}
