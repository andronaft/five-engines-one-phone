import { defineConfig } from 'vite';
// Compile-time switches of the round-2 builds (build_v2.sh): STUDY_SHADOWS=0 drops the shadow pass, STUDY_UNCAPPED=1 swaps
// the requestAnimationFrame loop for a MessageChannel loop that waits for the GPU. STUDY_OUT picks the output folder.
export default defineConfig({
  base: './',
  worker: { format: 'es' },
  define: {
    __SHADOWS__: JSON.stringify(process.env.STUDY_SHADOWS !== '0'),
    __UNCAPPED__: JSON.stringify(process.env.STUDY_UNCAPPED === '1'),
    __CULLED__: JSON.stringify(process.env.STUDY_CULLED === '1'), // round 3c
  },
  build: { target: 'es2022', chunkSizeWarningLimit: 2000, outDir: process.env.STUDY_OUT || 'dist' },
  // cross-origin isolation, so the bench page can call performance.measureUserAgentSpecificMemory()
  preview: { headers: { 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' } },
});
