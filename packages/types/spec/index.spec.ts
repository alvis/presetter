import { describe, expect, expectTypeOf, it, vi } from 'vitest';

import { asset, deferAsset, preset } from '#index';

import type {
  Preset,
  PresetContent,
  PresetContentContext,
  PresetContentGenerator,
  PresetDefinition,
  PresetGenerator,
} from '#index';

describe('fn:preset', () => {
  it('should create a preset with an object definition', () => {
    const result = preset('preset-name', {});
    const expected = { id: 'preset-name' } satisfies PresetDefinition;

    expect(result).toEqual(expected);
    expectTypeOf(result).toMatchTypeOf<Preset>();
  });

  it('should create a preset with a generator function', () => {
    const generator = ((_context) => ({
      extends: [],
    })) satisfies PresetGenerator;
    const result = preset('preset-name', generator);

    expect(result).toEqual(generator);
    expect(typeof result).toBe('function');
    expectTypeOf(result).toMatchTypeOf<Preset>();
  });
});

describe('fn:asset', () => {
  it('should create an asset with a content object', () => {
    const content = { key: 'value' };
    const result = asset(content);

    expect(result).toEqual(content);
    expectTypeOf(result).toMatchTypeOf<PresetContent<typeof content>>();
  });

  it('should create an asset with a generator function', () => {
    const generator = (() => ({
      key: 'value',
    })) satisfies PresetContentGenerator<{ key: string }>;
    const result = asset(generator);

    expect(result).toEqual(generator);
    expectTypeOf(result).toMatchTypeOf<
      PresetContent<ReturnType<typeof generator>>
    >();
  });
});

describe('fn:deferAsset', () => {
  const context = {} as PresetContentContext;

  it('should load the module only when the asset is resolved', async () => {
    const generate: PresetContentGenerator<string[]> = (current) => [
      ...(current ?? []),
      'added',
    ];
    const load = vi.fn(async () => ({ default: generate }));
    const deferred = deferAsset(load);

    expect(load).not.toHaveBeenCalled();
    await expect(deferred(['current'], context)).resolves.toEqual([
      'current',
      'added',
    ]);
    expect(load).toHaveBeenCalledTimes(1);
  });

  it('should pass the context to the loaded generator', async () => {
    const generate = vi.fn<PresetContentGenerator<string>>(() => 'content');

    await deferAsset(async () => ({ default: generate }))(undefined, context);

    expect(generate).toHaveBeenCalledWith(undefined, context);
  });

  it('should reject with the error of a module that fails to load', async () => {
    const deferred = deferAsset(async () => {
      throw new Error('broken plugin');
    });

    await expect(deferred(undefined, context)).rejects.toThrow('broken plugin');
  });
});
