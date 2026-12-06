import { fileURLToPath, URL } from 'node:url'
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

// https://vite.dev/config/
export default defineConfig({
  plugins: [vue()],
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url))
    }
  },
  build: {
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes('node_modules/@supabase/')) return 'vendor-supabase';
          if (id.includes('node_modules/zod/')) return 'vendor-zod';
          if (id.includes('node_modules/reka-ui/')) return 'vendor-admin-ui';
          if (id.includes('node_modules/gsap/') || id.includes('node_modules/lenis/')) return 'vendor-motion';
          if (id.includes('node_modules/vue/') || id.includes('node_modules/@vue/') || id.includes('node_modules/vue-router/')) {
            return 'vendor-vue';
          }
        }
      }
    }
  }
})
