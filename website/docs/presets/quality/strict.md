---
sidebar_position: 1
title: '@presetter/preset-strict'
---

# @presetter/preset-strict

Additional linting rules and quality enforcement for production-grade code.

## Purpose

This preset adds stricter linting rules and quality checks to any base preset.

## Installation

```bash
npm install --save-dev presetter @presetter/preset-strict
```

## Usage

```typescript
// presetter.config.ts
import { preset } from 'presetter';
import esm from '@presetter/preset-esm';
import strict from '@presetter/preset-strict';

export default preset('strict-project', {
  extends: [esm, strict]
});
```

Strict enables `eslint-plugin-unicorn`'s recommended checks, after any inherited configuration. It turns off the Unicorn rules that overlap rules strict already applies, conflict with formatting, need runtime libraries beyond ES2024 and Node.js 22, go against existing project conventions, or misfire on correctly typed code, and gives each one its reason inline. `unicorn/prefer-node-protocol` stays at warning severity to prefer `node:` prefixes for Node built-ins.

Strict also adds SonarJS's recommended checks and stricter core, TypeScript and security rules. The [README](https://github.com/alvis/presetter/blob/main/presets/strict/README.md) lists them. Turn off any rule in your `presetter.config.ts` override, as with any other preset rule.
