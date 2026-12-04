import { defineConfig } from 'vite';

export default defineConfig({
  server: {
    host: '0.0.0.0',
    port: 3000,
    strictPort: true,
    allowedHosts: ['.agent37.app', 'b7hmk95ije-3000.agent37.app'],
  },
  preview: {
    host: '0.0.0.0',
    port: 3000,
  },
});
