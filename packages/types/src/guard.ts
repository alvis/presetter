import type { PresetContent, PresetContentGenerator } from './content';
import type { Preset, PresetDefinition, PresetGenerator } from './preset';

/**
 * a type guard utility for forming a preset
 * @param id name of the preset
 * @param preset a preset definition or generator
 * @returns a preset object with the provided name
 */
export function preset(
  id: string,
  preset: Omit<PresetDefinition, 'id'> | PresetGenerator,
): Preset {
  return typeof preset === 'function'
    ? Object.assign(preset, { id })
    : { ...preset, id };
}

/**
 * a utility for defining a preset asset
 * @param asset a preset content or generator function
 * @returns a preset content object
 */
export function asset<T = any>(
  asset: PresetContentGenerator<T>,
): PresetContentGenerator<T>;
export function asset<T = any>(asset: PresetContent<T>): PresetContent<T>;
export function asset<T = any>(asset: PresetContent<T>): PresetContent<T> {
  return asset;
}

/**
 * defers loading the module of a generated asset until the asset is resolved
 * @param load imports the module that default-exports the generator
 * @returns a generator producing what the loaded one does
 */
export function deferAsset<T>(
  load: () => Promise<{ default: PresetContentGenerator<T> }>,
): PresetContentGenerator<T> {
  return async (current, context) => {
    const { default: generate } = await load();

    return generate(current, context);
  };
}
