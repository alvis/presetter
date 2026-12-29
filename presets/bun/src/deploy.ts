#!/usr/bin/env bun

import { resolve } from 'node:path';
import { parseArgs } from 'node:util';

import { build, file, semver, version } from 'bun';

/** files that a mistyped output path must never replace */
const SOURCE_FILE = /\.(?:[cm]?[jt]sx?|json)$/i;

const { main } = (await file('package.json').json()) as { main?: string };
const { positionals } = parseArgs({ allowPositionals: true });
const [out, entry = main] = positionals;

if (!out || !entry || positionals.length > 2 || SOURCE_FILE.test(out)) {
  console.error('Usage: npm run deploy -- <out> [entry file]');
  process.exit(1);
}

// NOTE: older versions succeed without writing the executable or its map, or write one that macOS refuses to run
if (!semver.satisfies(version, '>=1.4.1')) {
  console.error(`deploy needs Bun 1.4.1 or later, but this is ${version}`);
  process.exit(1);
}

await build({
  entrypoints: [resolve(entry)],
  compile: { outfile: resolve(out) },
  sourcemap: 'external',
});
