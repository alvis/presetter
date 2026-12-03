---
sidebar_position: 2
title: '@presetter/preset-react'
---

# @presetter/preset-react

React applications with TSX support and React-specific linting.

## Purpose

This preset adds TSX support and React linting to a base preset. Linting uses the complete `@eslint-react/eslint-plugin` recommended configuration, which includes Hooks and React Compiler checks, with a few focused overrides.

Since v10, React rules use the `@eslint-react/*` namespace in place of `react/*`. The [React rule migration table](https://github.com/alvis/presetter/blob/main/presets/react/README.md#react-eslint-rules) maps each earlier rule to its replacement or notes that it was removed, for your overrides and `eslint-disable` comments.

## Installation

```bash
npm install --save-dev presetter @presetter/preset-react
```

## Usage

```typescript
// presetter.config.ts
export { default } from '@presetter/preset-react';
```