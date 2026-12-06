import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import esbuild from 'esbuild';

/**
 * Compiles TypeScript source modules from `src/` into a temporary ESM bundle
 * so Node CLI scripts and tests evaluate the exact same catalog and Zod schemas
 * as the Vite browser build without duplicating source data.
 */
export async function loadCompiledSrcModule(relativeEntryPath, rootDir = process.cwd()) {
  const cacheBase = path.join(rootDir, 'node_modules', '.tmp');
  fs.mkdirSync(cacheBase, { recursive: true });
  const tmpDir = fs.mkdtempSync(path.join(cacheBase, 'midhy-ts-bridge-'));
  const outfile = path.join(tmpDir, 'bundle.mjs');
  const entryAbs = path.resolve(rootDir, relativeEntryPath);
  const srcRoot = path.resolve(rootDir, 'src');

  try {
    await esbuild.build({
      entryPoints: [entryAbs],
      outfile,
      bundle: true,
      format: 'esm',
      platform: 'node',
      target: 'node18',
      packages: 'external',
      plugins: [
        {
          name: 'tsconfig-at-alias',
          setup(build) {
            build.onResolve({ filter: /^@\// }, (args) => {
              const sub = args.path.slice(2);
              const base = path.join(srcRoot, sub);
              const candidates = [
                base,
                `${base}.ts`,
                `${base}.tsx`,
                `${base}.js`,
                `${base}.mjs`,
                path.join(base, 'index.ts'),
              ];
              for (const candidate of candidates) {
                if (fs.existsSync(candidate) && fs.statSync(candidate).isFile()) {
                  return { path: candidate };
                }
              }
              return { path: `${base}.ts` };
            });
          },
        },
      ],
    });

    const mod = await import(`${pathToFileURL(outfile).href}?t=${Date.now()}`);
    return mod;
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}
