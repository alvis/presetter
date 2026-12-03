import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { runGitCliff } from 'git-cliff';
import { describe, expect, it } from 'vitest';

/** a release section of a rendered changelog */
type Section = [heading: string, entries: string[]];

const CONFIG = fileURLToPath(
  new URL('../templates/cliff.yaml', import.meta.url),
);

// each case spawns a dozen git processes, which Windows runners take well over the default 5s to finish
describe('changelog template', { timeout: 60_000 }, () => {
  it('should list breaking commits once, under Breaking Changes ahead of every other group, with their pull request', async () => {
    const root = createRepo();

    try {
      const bang = commit(root, 'feat(api)!: drop the legacy endpoint (#11)');
      const fix = commit(root, 'fix: handle empty input');
      const footer = commit(
        root,
        'feat: support streams (#12)\n\nBREAKING CHANGE: readers must now\nhandle chunks\n\n* fix: a squashed commit',
      );
      const hyphen = commit(
        root,
        'build(deps): require node 22\n\nBREAKING-CHANGE: node 20 is no longer supported',
      );
      const feature = commit(root, 'feat: add a reader');

      expect(await renderRelease(root)).toEqual([
        [
          '💥 Breaking Changes',
          [
            `* **api:** drop the legacy endpoint (#11) (${bang})`,
            `* readers must now handle chunks (#12) (${footer})`,
            `* **deps:** node 20 is no longer supported (${hyphen})`,
          ],
        ],
        ['✨ Features', [`* add a reader (${feature})`]],
        ['🐞 Bug Fixes', [`* handle empty input (${fix})`]],
      ] satisfies Section[]);
    } finally {
      rmSync(root, { force: true, recursive: true });
    }
  });

  it('should keep unconventional commits in their type groups alongside breaking ones', async () => {
    const root = createRepo();

    try {
      const fixed = commit(root, 'fixed the thing');
      const bang = commit(root, 'feat(api)!: drop the legacy endpoint (#11)');
      const landed = commit(root, 'feature work landed');
      const documented = commit(root, 'documentation update');
      const fix = commit(root, 'fix: handle empty input');

      expect(await renderRelease(root)).toEqual([
        [
          '💥 Breaking Changes',
          [`* **api:** drop the legacy endpoint (#11) (${bang})`],
        ],
        ['✨ Features', [`* feature work landed (${landed})`]],
        [
          '🐞 Bug Fixes',
          [`* fixed the thing (${fixed})`, `* handle empty input (${fix})`],
        ],
        ['📚 Documentation', [`* documentation update (${documented})`]],
      ] satisfies Section[]);
    } finally {
      rmSync(root, { force: true, recursive: true });
    }
  });

  it('should keep a breaking commit that a skip rule would drop', async () => {
    const root = createRepo();

    try {
      commit(root, 'chore(release): publish v1.0.1');
      const protectedCommit = commit(
        root,
        'chore(release)!: move the release branch',
      );

      expect(await renderRelease(root)).toEqual([
        [
          '💥 Breaking Changes',
          [`* **release:** move the release branch (${protectedCommit})`],
        ],
      ] satisfies Section[]);
    } finally {
      rmSync(root, { force: true, recursive: true });
    }
  });

  it('should render no Breaking Changes section for a release with no breaking commit', async () => {
    const root = createRepo();

    try {
      const feature = commit(root, 'feat: add a reader');

      expect(await renderRelease(root)).toEqual([
        ['✨ Features', [`* add a reader (${feature})`]],
      ] satisfies Section[]);
    } finally {
      rmSync(root, { force: true, recursive: true });
    }
  });

  it('should list only the breaking commits touching the included path', async () => {
    const root = createRepo();

    try {
      const inside = commit(root, 'feat(a)!: rename the export', 'packages/a');
      commit(root, 'feat(b)!: drop the default export', 'packages/b');

      expect(
        await renderRelease(root, ['--include-path', 'packages/a/**']),
      ).toEqual([
        ['💥 Breaking Changes', [`* **a:** rename the export (${inside})`]],
      ] satisfies Section[]);
    } finally {
      rmSync(root, { force: true, recursive: true });
    }
  });
});

/**
 * create a scratch repository whose only commit is tagged v1.0.0
 * @returns the scratch repository
 */
function createRepo(): string {
  const root = mkdtempSync(join(tmpdir(), 'presetter-changelog-'));

  writeFileSync(join(root, 'gitconfig'), '');
  git(root, 'init', '-q', '-b', 'main');
  commit(root, 'feat: initial');
  git(root, 'tag', 'v1.0.0');

  return root;
}

/**
 * render the changelog of the unreleased commits as v2.0.0 with the preset's git-cliff configuration
 * @param root the scratch repository
 * @param args extra git-cliff arguments
 * @returns the headings of the release in order, each with its entries
 */
async function renderRelease(
  root: string,
  args: string[] = [],
): Promise<Section[]> {
  const { stdout } = await runGitCliff(
    ['--config', CONFIG, '--unreleased', '--tag', 'v2.0.0', ...args],
    { cwd: root, env: createEnv(root), stdio: 'pipe' },
  );

  return String(stdout)
    .split(/^### /m)
    .slice(1)
    .map((block): Section => {
      const [heading, ...lines] = block.trim().split('\n');

      return [heading!, lines.filter((line) => line.startsWith('* '))];
    });
}

/**
 * commit a change to the scratch repository
 * @param root the scratch repository
 * @param message the subject, body and footers to commit with
 * @param directory a directory to touch a file in, relative to the repository, or none for an empty commit
 * @returns the abbreviated hash of the commit, as the changelog shows it
 */
function commit(root: string, message: string, directory?: string): string {
  if (directory) {
    mkdirSync(join(root, directory), { recursive: true });
    writeFileSync(join(root, directory, 'index.ts'), `// ${message}\n`);
    git(root, 'add', directory);
  }

  git(root, 'commit', '-q', '--allow-empty', '-m', message);

  return git(root, 'rev-parse', 'HEAD').slice(0, 7);
}

/**
 * run git in the scratch repository, isolated from the caller's git configuration
 * @param root the scratch repository
 * @param args the git arguments
 * @returns the trimmed output
 */
function git(root: string, ...args: string[]): string {
  // eslint-disable-next-line sonarjs/no-os-command-from-path -- git is a prerequisite of the changelog
  return execFileSync('git', args, {
    cwd: root,
    env: createEnv(root),
    encoding: 'utf8',
    stdio: 'pipe',
  }).trim();
}

/**
 * create the environment of a scratch run, with no git configuration or variables of the caller
 * @param root the scratch repository
 * @returns the environment
 */
function createEnv(root: string): NodeJS.ProcessEnv {
  const inherited = Object.entries(process.env).filter(
    ([key]) => !key.startsWith('GIT_'),
  );

  return {
    ...Object.fromEntries(inherited),
    GIT_CONFIG_GLOBAL: join(root, 'gitconfig'),
    GIT_CONFIG_NOSYSTEM: '1',
    GIT_AUTHOR_NAME: 'test',
    GIT_AUTHOR_EMAIL: 'test@example.com',
    GIT_COMMITTER_NAME: 'test',
    GIT_COMMITTER_EMAIL: 'test@example.com',
  };
}
