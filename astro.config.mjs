import { defineConfig } from "astro/config";

// Plain hashed names for everything in /assets.
const output = {
  entryFileNames: "assets/[hash].js",
  chunkFileNames: "assets/[hash].js",
  assetFileNames: "assets/[hash][extname]",
};

export default defineConfig({
  site: "https://freeyouromni.com",
  devToolbar: { enabled: false },
  build: { assets: "assets", inlineStylesheets: "never" },
  vite: {
    build: { assetsInlineLimit: 0, cssTarget: "esnext" },
    environments: {
      client: { build: { rollupOptions: { output } } },
      prerender: {
        build: { rollupOptions: { output: { assetFileNames: output.assetFileNames } } },
      },
    },
  },
});
