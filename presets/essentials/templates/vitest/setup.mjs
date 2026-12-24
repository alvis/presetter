// copied unchanged next to a `scope.json`, which names the setup file, its globs and the runner that applies them
import scope from './scope.json' with { type: 'json' };

const { runSetupFile } = await import(/* @vite-ignore */ scope.runner);

await runSetupFile(scope.target, scope.key);

// nothing calls this: Vitest follows the import, which the essentials preset redirects to the setup file
export const link = () => import('./scoped-setup.mjs');
