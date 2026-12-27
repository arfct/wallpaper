import { fileURLToPath } from 'node:url';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'vitest/config';

const repo = (path: string) => fileURLToPath(new URL(`../${path}`, import.meta.url));

export default defineConfig({
  // Relative, so a build also runs from a folder of another site.
  base: './',
  plugins: [tailwindcss()],
  resolve: {
    // The palettes, and the files `tools/textures.py` writes, read from the Kotlin's copy so there isn't a third.
    alias: {
      '@palettes': repo(
        'android/wallpaper-core/src/main/resources/com/artifact/wallpaper/core/palettes',
      ),
      '@textures': repo(
        'android/wallpaper-core/src/main/resources/com/artifact/wallpaper/core/textures',
      ),
    },
  },
  server: { fs: { allow: [repo('')] } },
  worker: { format: 'es' },
  // The larger tiles take CI's Mac over the usual 5 seconds.
  test: { testTimeout: 60_000 },
});
