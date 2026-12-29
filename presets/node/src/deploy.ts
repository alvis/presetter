#!/usr/bin/env node

import { execFileSync } from 'node:child_process';
import { readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { parseArgs } from 'node:util';

import { build } from 'rolldown';

/** files that a mistyped output path must never replace */
const SOURCE_FILE = /\.(?:[cm]?[jt]sx?|json)$/i;

const { main } = JSON.parse(await readFile('package.json', 'utf8')) as {
  main?: string;
};
const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: { 'bundle-only': { type: 'boolean' } },
});
const [out, entry = main] = positionals;

if (!out || !entry || positionals.length > 2 || SOURCE_FILE.test(out)) {
  console.error('Usage: npm run deploy -- <out> [entry file]');
  process.exit(1);
}

const suffix =
  process.platform === 'win32' && !/\.exe$/i.test(out) ? '.exe' : '';
const output = resolve(`${out}${suffix}`);
const bundle = resolve(dirname(output), 'sea-bundle.mjs');
const config = resolve(dirname(output), 'sea-config.json');

await build({
  input: resolve(entry),
  platform: 'node',
  output: {
    file: bundle,
    format: 'esm',
    codeSplitting: false,
    sourcemap: 'hidden',
  },
});

await writeFile(
  config,
  JSON.stringify({
    main: bundle,
    mainFormat: 'module',
    output,
    useSnapshot: false,
    disableExperimentalSEAWarning: true,
  }),
);

if (!values['bundle-only']) {
  execFileSync(process.execPath, ['--build-sea', config], { stdio: 'inherit' });

  // NOTE: packaging leaves the executable unsigned, and macOS on Apple silicon kills unsigned code
  if (process.platform === 'darwin') {
    execFileSync('/usr/bin/codesign', ['--sign', '-', output], {
      stdio: 'inherit',
    });
  }
}
