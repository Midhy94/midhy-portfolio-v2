import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import esbuild from 'esbuild';
const ROOT_DIR = process.cwd();

export async function loadPortfolioHarness(options = {}) {
  const gateEnabled = options.gateEnabled ?? true;
  const tmpDir = fs.mkdtempSync(path.join(ROOT_DIR, 'node_modules', '.tmp', 'd41-harness-'));

  const stubPlugin = {
    name: 'd41-harness-stubs',
    setup(build) {
      build.onResolve({ filter: /^@\// }, (args) => {
        const sub = args.path.slice(2);
        if (sub === 'lib/supabaseClient') return { path: 'stub:supabaseClient', namespace: 'd41' };
        if (sub === 'admin/composables/useAdminAuth') return { path: 'stub:useAdminAuth', namespace: 'd41' };
        const abs = path.join(ROOT_DIR, 'src', sub);
        for (const ext of ['', '.ts', '.js']) {
          if (fs.existsSync(abs + ext) && fs.statSync(abs + ext).isFile()) {
            return { path: abs + ext };
          }
        }
        return { path: `${abs}.ts` };
      });
      build.onResolve({ filter: /^vue-router$/ }, () => ({ path: 'stub:vueRouter', namespace: 'd41' }));

      build.onLoad({ filter: /^stub:supabaseClient$/, namespace: 'd41' }, () => ({
        contents: `
          let __mockClient = null;
          export function setMockClient(c) { __mockClient = c; }
          export function getAdminSupabaseClient() { return __mockClient; }
          export function getPublicSupabaseClient() { return __mockClient; }
          export function isSupabaseConfigured() { return true; }
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));

      build.onLoad({ filter: /^stub:useAdminAuth$/, namespace: 'd41' }, () => ({
        contents: `
          import { ref } from 'vue';
          export const __authStatus = ref('authenticated_aal2');
          export function useAdminAuth() { return { status: __authStatus }; }
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));

      build.onLoad({ filter: /^stub:vueRouter$/, namespace: 'd41' }, () => ({
        contents: `
          import { reactive } from 'vue';
          export const __mockRoute = reactive({ query: {} });
          export const __mockRouter = {
            async replace(loc) {
              const next = {};
              for (const [k, v] of Object.entries(loc?.query ?? {})) {
                if (v !== undefined && v !== null) next[k] = String(v);
              }
              __mockRoute.query = next;
            },
          };
          export function useRoute() { return __mockRoute; }
          export function useRouter() { return __mockRouter; }
          export function onBeforeRouteLeave() {}
        `,
        loader: 'js',
        resolveDir: ROOT_DIR,
      }));
    },
  };

  const entryFile = path.join(tmpDir, 'entry.ts');
  fs.writeFileSync(
    entryFile,
    `
    import { ref, effectScope, nextTick } from 'vue';
    import { setMockClient } from '@/lib/supabaseClient';
    import { __mockRoute } from 'vue-router';
    import { useCmsRecordController } from '@/admin/composables/useCmsRecordController';
    import { useAdminRecordSelection } from '@/admin/composables/useAdminRecordSelection';
    import { useConfirmDialog } from '@/admin/composables/useConfirmDialog';
    import * as contentService from '@/admin/services/adminContentService';
    export { useStudyCreation } from '@/admin/composables/useStudyCreation';
    export * as editor from '@/admin/utils/caseStudyEditor';
    import * as releaseGate from '@/admin/config/releaseGate';
    export {
      ref,
      effectScope,
      nextTick,
      setMockClient,
      __mockRoute,
      useCmsRecordController,
      useAdminRecordSelection,
      useConfirmDialog,
      contentService,
      releaseGate,
    };
  `
  );

  const outfile = path.join(tmpDir, 'bundle.mjs');
  await esbuild.build({
    entryPoints: [entryFile],
    outfile,
    bundle: true,
    format: 'esm',
    platform: 'node',
    target: 'node20',
    packages: 'external',
    define: {
      'import.meta.env': JSON.stringify({
        VITE_ENABLE_ADMIN_MUTATIONS: gateEnabled ? 'true' : 'false',
        VITE_SUPABASE_URL: 'https://example.supabase.co',
        VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_mock_key_00000000000000',
      }),
    },
    plugins: [stubPlugin],
  });

  const mod = await import(`${pathToFileURL(outfile).href}?t=${Date.now()}`);
  return {
    mod,
    cleanup() {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    },
  };
}
