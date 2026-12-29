# 🏛️ Presetter Architecture

> A diagram-led tour of the Presetter engine, preset ecosystem, and monorepo topology. If you are new to the codebase, start here; if you are extending it, keep this open alongside `packages/presetter/src/`.

---

## 1. 🎯 Purpose & Scope

**Presetter** is split into two concerns that meet at bootstrap time:

- The **engine** (`packages/presetter`) is a template processor and script merger. It reads a project's `presetter.config.ts`, walks the `extends` graph of presets, resolves variables, processes templates, applies user overrides, and serialises the final assets to disk (`tsconfig.json`, ESLint config, Vitest config, `.gitignore`, etc.). It also composes `package.json` scripts and resolves preset-local binaries at runtime.
- **Presets** (`presets/*`) are pure content packages. They ship declarative `templates/`, `supplementary/`, `variables`, `scripts`, and optionally inherit from other presets. They are consumed by the engine; they never mutate the file system themselves. A preset may also ship a command for one of its own scripts when no existing tool covers it, as `preset-node` and `preset-bun` do for `deploy`. It runs only when that script does, never during bootstrap.

This separation is the core architectural invariant: **engines process, presets declare**. Every feature below is a consequence of keeping that line clean.

---

## 2. 🗺️ Big-Picture Flow

What happens between `npm install` and a working dev environment:

```mermaid
flowchart LR
  NPM[npm install] --> BOOT[presetter bootstrap]
  BOOT --> CFG[Read presetter.config.ts]
  CFG --> RES[Resolve preset graph]
  RES --> VAR[Resolve variables]
  VAR --> TPL[Process templates]
  TPL --> OVR[Apply local overrides]
  OVR --> WR[Write generated configs]
  WR --> OUT[(tsconfig.json, eslint.config, vitest.config, ...)]
```

Every arrow is a pure function in the engine: input comes from presets + user config, output is the next stage's input. The only side effect is the last step (`WR`).

---

## 3. 🧠 Two-Pass Resolution

The heart of the engine lives in `packages/presetter/src/resolve.ts`. Resolution is split into two passes so that inheritance can be computed independently of template substitution.

```mermaid
sequenceDiagram
  participant Tmpl as Template (caller)
  participant Res as resolve.ts
  participant Ctx as context.ts
  participant Pre as preset/*
  participant Tpl as template/*

  Tmpl->>Res: resolve(url)
  Res->>Ctx: resolveProjectContext()
  Ctx-->>Res: { root, packageJson, config }
  Res->>Pre: resolvePresetterConfig()
  Pre->>Pre: resolvePreset() — Pass 1: inheritance
  Pre-->>Res: merged preset graph
  Res->>Pre: resolveVariables()
  Pre-->>Res: resolved variable map
  Res->>Tpl: resolveAsset() — Pass 2: templating + override
  Tpl-->>Res: final asset content
  Res-->>Tmpl: { assets, scripts, supplementary }
```

**How to read the passes:**

- **Pass 1 — inheritance.** `preset/resolvePreset` walks every `extends` edge depth-first, merging child preset content on top of parents. The output is a single flattened preset object; no `{variable}` tokens have been substituted yet.
- **Pass 2 — templating + override.** `template/substitute` replaces `{variable}` tokens in every asset using the resolved variable map, then `template/merge` applies any local `override` block from the caller. Templating runs _after_ inheritance so parents can define variables and children (or the end user) can redefine them.
- **Pass 3 — serialisation (implicit).** The caller (typically `executable/entry.ts bootstrap`) takes the result of `resolve` and writes it to disk via `serialization.ts` + `io.ts`. The engine core never writes files itself.

---

## 4. 📂 Repository Layout

```
presetter/
├── packages/        ← engine + shared types (published to npm)
├── presets/         ← official preset content packages
├── website/         ← Docusaurus documentation site (presetter.dev/presetter)
├── e2e/             ← end-to-end integration tests across real workspaces
├── examples/        ← minimal consumer projects used for manual sanity checks
└── assets/          ← logos, demo GIFs, before/after imagery for marketing
```

Everything shippable is in `packages/` and `presets/`. The other directories support development and documentation only.

---

## 5. 🎛️ Core Engine Modules

Files live under `packages/presetter/src/`. One-line gloss each:

| File               | Responsibility                                                          |
| ------------------ | ----------------------------------------------------------------------- |
| `index.ts`         | Public entry point; re-exports the stable API surface.                  |
| `context.ts`       | Locates project root and loads `package.json` + `presetter.config.ts`.  |
| `resolve.ts`       | Orchestrates the two-pass resolution pipeline.                          |
| `parsing.ts`       | Parses and normalises preset definitions (YAML, JSON, JS).              |
| `serialization.ts` | Serialises resolved assets back to the correct on-disk formats.         |
| `io.ts`            | Low-level file system helpers (read/write/diff).                        |
| `scripts.ts`       | Merges preset scripts with local `package.json` scripts.                |
| `run.ts`           | `run` / `run-s` / `run-p` command runner; resolves preset `.bin` paths. |
| `task.ts`          | Task graph and execution primitives used by `run.ts`.                   |
| `debugger.ts`      | Shared `debug` namespace for engine tracing.                            |

**Subsystems** (each has its own directory):

- `executable/` — CLI entrypoints. `entry.ts` wires `yargs` to the resolver; `error.ts` formats user-facing diagnostics.
- `preset/` — Preset-side concerns. `bootstrap.ts` drives `presetter bootstrap`, `project.ts` handles project-level metadata, `scripts.ts` merges preset scripts, plus `config/` and `resolution/` submodules.
- `template/` — Template processing. `merge.ts` implements the override merge algorithm; `substitute.ts` does `{variable}` interpolation.
- `utilities/` — Shared helpers (`display.ts`, `mapping.ts`, `object.ts`).

---

## 6. 🧩 Preset Anatomy

Every preset is a tiny npm package with a fixed shape:

```mermaid
flowchart TB
  subgraph P["@presetter/preset-<name>"]
    PJ[package.json<br/>peer deps + metadata]
    SRC[src/<br/>preset definition]
    TPL[templates/<br/>config templates]
    OVR[supplementary/<br/>override fragments]
  end
  BASE[@presetter/preset-essentials]
  P -. extends .-> BASE
```

A preset's `src/index.ts` is typically just a `preset()` call:

```typescript
import { preset } from 'presetter';
import essentials from '@presetter/preset-essentials';

export default preset('node', {
  extends: [essentials],
  variables: { target: 'ES2023' },
  scripts: {
    /* preset-defined lifecycle scripts */
  },
});
```

Nothing else is required — templates are discovered relative to the preset's package root.

A command a preset ships lives in `src/` and is published through `bin`, so its scripts call it by name: `deploy: presetter-node-deploy`.

---

## 7. 🌐 Package Dependency Graph

This is the authoritative dependency graph; other docs should link here rather than duplicate it.

```mermaid
graph TD
  T[types]
  P[presetter]
  E[preset-essentials]
  S[preset-strict]
  M[preset-esm]
  C[preset-cjs]
  H[preset-hybrid]
  B[preset-bun]
  ND[preset-node]
  W[preset-web]
  R[preset-react]
  N[preset-next]
  U[preset-rollup]
  O[preset-monorepo]

  P --> T
  E --> T
  M --> E
  C --> E
  H --> E
  B --> E
  ND --> E
  S --> T
  W --> T
  R --> W
  N --> M
  N --> S
  N --> R
  U --> T
  O --> M
  O --> S
```

**Edge legend:** `A --> B` means _A depends on B_ (either as `peerDependency`, `dependency`, or as a `preset.extends` target). `preset-essentials` is the de facto base for runtime/module-system presets; `preset-next` is a composite that fans in from `esm`, `strict`, and `react`.

---

## 8. 🏃 Runtime Topology

When a consumer runs a script, the engine sits on the execution path:

```mermaid
flowchart LR
  USR[npm run test] --> RUN[presetter run test]
  RUN --> MRG[scripts.ts<br/>merge preset + local]
  MRG --> PATH[Prepend preset .bin to PATH]
  PATH --> EXEC[Execute resolved command]
```

- `preset/scripts.ts` flattens preset-level scripts and composes them with the consumer's `package.json` scripts.
- `run.ts` resolves the target command, walks each preset's `node_modules/.bin`, prepends those directories to `PATH`, and spawns the process via `execa`. This is what lets presets ship their own `vitest`/`eslint` without hoisting.

---

## 9. 🧪 Testing & 📦 Release Topology

- **Unit tests** live next to source under `spec/` folders in each package (Vitest). Co-location keeps tests within arm's reach of the code under test.
- **End-to-end tests** live in `e2e/` and exercise real bootstrap flows against fixture workspaces.
- **Changelog generation** is driven by `cliff.yaml` (git-cliff) at the repo root, generated from the essentials preset's template. Its `tag_pattern` matches stable tags only, so prerelease tags never cap the next version or split the changelog.
- **Releases are lock-step and published from a GitHub release.** `npm run release:pr [-- <phase>.<n>]` prepares one release commit on `releases/next` and opens its pull request; merging it bumps the versions and changelogs, and publishes nothing. A maintainer then publishes a GitHub release on a new `v*` tag, which fires `release: published` and runs [`release.yaml`](.github/workflows/release.yaml). There is no `push: tags` trigger, since a release published with a new tag fires that too, and no `released` trigger, since promoting a pre-release fires it. Its resolve step reads the release with `gh release view` for the `release` event, a `workflow_dispatch` rerun and a `workflow_call`, the last two naming it in a `tag` input, refuses drafts, missing releases and tags without `v`, and picks the mode from the pre-release flag. It then runs the publish action of its own commit in tag mode (`release-tag`). A full release goes through release mode: every public package must carry the tag's version, it publishes with `pnpm publish -r` under `latest`, or under the phase dist-tag for a suffixed tag (npm trusted publishing, which binds to the file name `release.yaml`), a stable version prunes every published pre-release up to it, keeping the tags, and `releases/next` is deleted only while it carries the version. A pre-release goes through preview mode, which refuses a plain tag before the build and uploads `<package>-<version>.tgz` tarballs onto that release. Both rewrite the release notes from git-cliff unless it finds no commits for the version, and a run of one tag never cancels one in progress, so a rerun skips what is already done.
- **Preview builds skip npm.** [`preview.yaml`](.github/workflows/preview.yaml) is dispatched by hand and runs the publish action of its own commit in preview mode with no `release-tag`, which attaches every public package as a tarball to a new GitHub prerelease, dated `<next>[-<phase>]-<date>-<sha>`, with internal dependencies rewritten to the sibling tarball URLs. It creates that release with `GITHUB_TOKEN`, which starts no workflow, so it never runs `release.yaml`, whose resolve step skips dated tags as well. Both workflows also accept `workflow_call`, from any repository, since they check their own commit out like the wrappers below, and take `publish.yaml`'s runner and registry inputs, passed straight to the action, plus a `registry-tokens` secret, so a repository on its own registry calls them as they are; each input's empty value, which is also its value on Presetter's own `release` and `workflow_dispatch` runs, keeps the settings above. `release.yaml` lists the caller's `registry-tokens` before `NPM_AUTH_TOKEN`'s npmjs line, so a caller's own npmjs token wins and an unset `NPM_AUTH_TOKEN` never shadows it. Assets are uploaded after a release is published, so the repository keeps immutable releases off.
- **Publishing is a shared action too.** [`actions/publish/action.yaml`](.github/actions/publish/action.yaml) checks out, installs, builds, tests and publishes every public package in `release`, `preview` or `republish` mode, resolving each package's registry with [`registry.sh`](.github/actions/publish/registry.sh). [`packages.sh`](.github/actions/publish/packages.sh) lists `pnpm ls -r` only when `pnpm-workspace.yaml` exists, so a standalone repository publishes its root alone, never a nested fixture, and every mode names each package directory in its own `--filter`. Nothing stores credentials: each git command that reaches origin carries a one-off auth header from the job token, with the caller's git hooks off, and `pnpm publish`, `pnpm pack` and git-cliff run without it; [`workflows/publish.yaml`](.github/workflows/publish.yaml) wraps it like the quality wrapper, adding a job gate that skips pushes not titled `chore(release): publish v` and a queue that never cancels a running publish. Its `release-tag` input switches on tag mode for callers that publish from a GitHub release, as presetter does; left empty, the Release PR flow and the dated preview run unchanged. [`spec/simulate.sh`](.github/actions/publish/spec/simulate.sh) runs every mode against stubbed `pnpm`, `gh`, `git` and `curl`.
- **Keeping the token from pnpm and git-cliff has limits.** It stops accidental exposure, such as a lifecycle script or a git hook that logs its environment. It is no security boundary against code that ran earlier in the job: the install, build and test steps run the caller's dependencies and scripts, which can write to `$GITHUB_ENV` or change files on disk that the Publish step later runs. The action restores no cache either, not even the pnpm store, so a cache entry another run wrote cannot reach a job that can publish.

### Shared quality gate

Presetter also ships a CI quality gate for pnpm repositories, as a composite action plus a thin reusable workflow:

```mermaid
flowchart LR
  WC[caller workflow] -->|uses @vX.Y.Z| WF[workflows/quality.yaml<br/>one job: draft skip, runner, concurrency]
  WF -->|own commit, from .presetter| ACT[actions/quality<br/>every input and step]
  AC[caller job with own steps] -->|uses @vX.Y.Z| ACT
  ACT --> GATE[conflict-gate.sh<br/>pull request stack]
  ACT --> SCOPE[change-scope.sh<br/>merge bases, lint files]
  ACT --> SH[run-test.sh<br/>tests and lint]
```

- **The action owns everything.** [`actions/quality/action.yaml`](.github/actions/quality/action.yaml) declares every input and runs every step: the pull request conflict gate, checkout, pnpm and Node.js setup, registry auth and install, change-scope detection, tool cache restore, type check, unit/integration/end-to-end tests, lint with a drift check, and tool cache save. Registry auth lives in [`actions/shared/registry-auth.sh`](.github/actions/shared/registry-auth.sh), which the quality and publish actions both source into the step that needs it: each registry tries OIDC, then its token, then stays anonymous. [`run-test.sh`](.github/actions/quality/run-test.sh) runs each test kind and lint as `pnpm run <script> -- [<changed-files-args> <files...>] <args> [--changed <commit>] <coverage args>`, then once more over whole directories when a dependency change reaches some. The step scripts are plain bash, so [`spec/simulate.sh`](.github/actions/quality/spec/simulate.sh) runs them locally against a fake GitHub API, a throwaway pull request stack and a recording `pnpm`.
- **Conflicts stop a pull request before install.** On `pull_request`, [`conflict-gate.sh`](.github/actions/quality/conflict-gate.sh) reads the pull request through the REST API with `github.token`, polling briefly while `mergeable` is still `null`, and fails the job when it is `false`. It then walks down the stack: while the base isn't a stop branch (the default branch, plus any listed in `stack-stop-branches`, such as a git-flow `develop`) and an open pull request has that base as its head, it checks that layer the same way and moves to its base. The branch where the walk stops is the stack's final target, the `stack-target` output. Two open pull requests with one head branch, or a walk that revisits a pull request, fail the job, as the stack is then ambiguous or loops. An unread stack is not a checked one, so any API error fails the job with the API's message, and a 403 asks the caller for `pull-requests: read` unless the message names a rate limit; a `mergeable` that stays `null` only warns, as it is not a known conflict. `conflict-gate: false` skips the gate and its API reads. When a configured suite, integration or end-to-end, runs only on the tip (the default), the gate also looks for an open pull request, draft or not, based on this one's branch, and those tests run only when there is none, unless a label input decides for that suite: the tip's run covers the layers below it as they were when it started. `integration-test-tip-only: false` and `end-to-end-test-tip-only: false` run them on every layer, as does a gate that is off, since nothing then reads the stack. A fork's branch and a stop branch are always a tip, as pull requests based on a branch of that name are not layers above it.
- **Unit and integration tests scope to different bases.** [`change-scope.sh`](.github/actions/quality/change-scope.sh) computes two merge bases with `HEAD` (the `refs/pull/N/merge` commit): with `origin/<base branch>` for unit tests and lint, and with `origin/<stack target>` for integration tests, fetching either branch when the checkout lacks it. Unit tests run vitest `--changed <unit base>`, so a stacked layer tests only its own change; integration tests run `--changed <integration base>`, so they cover everything the stack brings to the trunk. The coverage run gets `--coverage.changed` with the same commit. Lint still receives the changed files since the unit base. Neither run would see a changed dependency, as vitest follows imports only within the repository, so when `pnpm-lock.yaml` or `pnpm-workspace.yaml` changes, [`dependency-scope.mjs`](.github/actions/quality/dependency-scope.mjs) compares the two lockfiles: a package is reached when its own entry, or any installed package below it, differs, and so is every workspace package that links to it. Those packages' tests all run, in a second run, and lint runs in full, as type-aware rules read the dependency's types. It reads the lockfile's fixed layout itself, as the action installs nothing of its own, and stops at the first thing it doesn't recognise. That, an install setting the lockfile doesn't show, a change to the root package's own dependencies or to vitest, which every package's tests use whether or not they name it, or one that reaches every package means a full run. A `full-run-paths` match in the pull request's own files, deletions and renames included, runs everything in full; one only in a lower layer runs just the integration tests in full. The fallback fetch can't authenticate on a private repository checked out with `persist-credentials: false`, so a missing merge base there means a full run. A `workflow_dispatch` on a branch other than the default one is scoped the same way, with the default branch as its base; every other event runs in full.
- **Only the default branch saves the pnpm store.** Every branch can restore that store, and a changed lockfile falls back to the newest one and downloads what it lacks, while a store saved by a branch serves that branch alone and takes longer to upload than it saves. A repository that never runs the action on its default branch has no store to restore.
- **Only a passing run saves the tool cache.** ESLint doesn't cache a file it fixes, but keeps the file's earlier clean result under the hash of the source before the fix. A cache saved after lint rewrote a file would make the next run skip that same source and pass. With `fail-on-lint-changes` off, a run that rewrote a file passes and still saves such a cache, so the caches need clearing when the check is turned back on. A run that fails before lint has no new lint results to save, and as an entry is keyed by commit and can't be overwritten, saving one would keep a passing re-run from storing its own.
- **The workflow is a wrapper.** [`workflows/quality.yaml`](.github/workflows/quality.yaml) is one job that skips draft pull requests, takes the runner as a label or a JSON `runs-on` value, and cancels superseded runs of a pull request. Its job-level concurrency group, `<caller workflow>-quality-<ref>-<runner>-<node-version>` with the run id in place of the ref on any other event, never cancels a push for the one after it, keeps a caller's matrix legs apart, and never equals the caller's usual `<workflow>-<ref>` group: a called workflow sees the caller's `github.workflow`, so an identical group would cancel the caller. It checks out the caller's repository, then its own commit sparsely into `.presetter`, which it adds to `.git/info/exclude`, and runs `./.presetter/.github/actions/quality` with `checkout: 'false'`, passing through every other action input. Callers with no steps of their own use the workflow; callers that need steps before install or after lint use the action.
- **The ref called is the code run.** Every reusable workflow, the wrappers, `release.yaml` and `preview.yaml`, checks out `job.workflow_repository` at `job.workflow_sha`, which in a called workflow name the called file and its commit, and runs the action from that checkout. No action ref is pinned inside, so nothing is rewritten at release time, and a caller on a tag, a branch, a SHA or a pre-release tag always runs the action of that same commit. Only `.github/actions` is checked out, with no stored credentials and no `package.json` for pnpm to find. The wrapper must check out the caller's repository before the action can run, so the quality wrapper's checkout precedes the conflict gate, and a conflicting pull request fails at the checkout. The `job.workflow_*` context exists on github.com, not on GitHub Enterprise Server; actionlint doesn't know it yet, so [`.github/actionlint.yaml`](.github/actionlint.yaml) lets those two properties through in those four workflows only.
- **Presetter runs the local action, not the wrapper.** [`test.yaml`](.github/workflows/test.yaml) runs a three-OS matrix that type checks, tests and builds, without coverage or lint; [`coverage.yaml`](.github/workflows/coverage.yaml) collects unit coverage; [`style.yaml`](.github/workflows/style.yaml) only lints. All three call `./.github/actions/quality`, so CI always runs the commit's own action. The wrappers' shape, the self-checkout included, is checked by the publish simulation and actionlint, and every release runs the same self-checkout through `release.yaml`.
- **Callers own triggers and permissions.** The workflow sets no `permissions`, because a called workflow can only narrow the caller's grant: requiring `id-token: write` would fail callers that don't grant it, and `contents: read` alone would strip the `id-token` that OIDC callers grant. Callers that run on `pull_request` grant `pull-requests: read` for the conflict gate. The action sets no `concurrency`, and neither reads `vars`.

The consumer guide is [website/docs/advanced/continuous-integration.md](website/docs/advanced/continuous-integration.md).

---

## 10. 🔌 Extension Points

The smallest custom preset is a single file:

```typescript
import { preset } from 'presetter';

export default preset('my-preset', {
  variables: { source: 'src', output: 'dist' },
  scripts: { build: 'tsc', test: 'vitest' },
  assets: {
    'tsconfig.json': {
      compilerOptions: { target: 'ES2024', module: 'ESNext' },
    },
  },
});
```

From there you can:

- Add a `templates/` directory and reference files by relative path to take advantage of `{variable}` substitution.
- Set `extends: [somePreset]` to inherit from an existing preset; your declarations win on merge.
- Publish the package under the `@presetter/preset-*` convention (or any scope — the engine only cares about the exported default).

For the full type surface of `preset()`, `PresetDefinition`, variables, and override maps, see **[packages/types](packages/types)**.
